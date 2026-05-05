import Foundation
import IOKit
import IOKit.usb

/// Monitors USB bus for MTP device attach/detach using IOKit notifications.
class MTPDeviceMonitor {

    var onDeviceAttached: ((MTPDevice, MTPSession) -> Void)?
    var onDeviceDetached: ((String) -> Void)? // identifier "bus:dev"

    private var notifyPort: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    private var sessions: [String: MTPSession] = [:]
    private let sessionLock = NSLock()
    private var isPolling = false

    init() {
        LIBMTP_Init()
    }

    deinit {
        stop()
    }

    // MARK: - Start / Stop

    func start() {
        NSLog("[MTPMonitor] start() called")
        notifyPort = IONotificationPortCreate(kIOMainPortDefault)
        guard let port = notifyPort else {
            NSLog("[MTPMonitor] ERROR: IONotificationPortCreate failed")
            return
        }

        let runLoopSource = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)
        NSLog("[MTPMonitor] run loop source added")

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        // Attach notifications — drain the initial iterator to catch already-connected devices
        let matchingDict = IOServiceMatching(kIOUSBDeviceClassName) as NSMutableDictionary
        let kr = IOServiceAddMatchingNotification(
            port,
            kIOFirstMatchNotification,
            matchingDict,
            { context, iterator in
                guard let ctx = context else { return }
                NSLog("[MTPMonitor] kIOFirstMatchNotification fired")
                Unmanaged<MTPDeviceMonitor>.fromOpaque(ctx).takeUnretainedValue()
                    .handleAttached(iterator: iterator)
            },
            selfPtr,
            &addedIterator
        )
        NSLog("[MTPMonitor] IOServiceAddMatchingNotification result: \(kr), iterator: \(addedIterator)")
        handleAttached(iterator: addedIterator)

        // Detach notifications
        let matchingDict2 = IOServiceMatching(kIOUSBDeviceClassName) as NSMutableDictionary
        IOServiceAddMatchingNotification(
            port,
            kIOTerminatedNotification,
            matchingDict2,
            { context, iterator in
                guard let ctx = context else { return }
                Unmanaged<MTPDeviceMonitor>.fromOpaque(ctx).takeUnretainedValue()
                    .handleDetached(iterator: iterator)
            },
            selfPtr,
            &removedIterator
        )
        handleDetached(iterator: removedIterator)
    }

    func stop() {
        if addedIterator != 0   { IOObjectRelease(addedIterator);   addedIterator = 0 }
        if removedIterator != 0 { IOObjectRelease(removedIterator); removedIterator = 0 }
        if let port = notifyPort { IONotificationPortDestroy(port); notifyPort = nil }
        sessionLock.lock()
        isPolling = false
        for session in sessions.values { session.close() }
        sessions.removeAll()
        sessionLock.unlock()
    }

    // MARK: - IOKit Callbacks

    private func handleAttached(iterator: io_iterator_t) {
        // Drain the iterator (required to arm future notifications)
        var count = 0
        var service = IOIteratorNext(iterator)
        while service != 0 {
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
            count += 1
        }
        NSLog("[MTPMonitor] handleAttached: drained \(count) services, calling scan")
        scanForNewMTPDevices()
    }

    private func handleDetached(iterator: io_iterator_t) {
        // Drain the iterator (required to arm future notifications)
        var service = IOIteratorNext(iterator)
        while service != 0 {
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        // On any USB detach, find sessions whose device is no longer present.
        scanForRemovedMTPDevices()
    }

    // MARK: - Device Scan

    private func scanForNewMTPDevices(pollCount: Int = 0) {
        // Only one poll chain at a time — IOKit may fire the notification multiple
        // times during a single plug-in (once per USB reconnect during MTP switch).
        if pollCount == 0 {
            sessionLock.lock()
            let alreadyPolling = isPolling
            if !alreadyPolling { isPolling = true }
            sessionLock.unlock()
            if alreadyPolling {
                NSLog("[MTPMonitor] scan already in progress, ignoring duplicate notification")
                return
            }
        }

        NSLog("[MTPMonitor] scanForNewMTPDevices called (pollCount=\(pollCount))")
        DispatchQueue.global(qos: .userInitiated).async {
            NSLog("[MTPMonitor] calling LIBMTP_Detect_Raw_Devices")
            var rawDevices: UnsafeMutablePointer<LIBMTP_raw_device_struct>?
            var numDevices: Int32 = 0
            let ret = LIBMTP_Detect_Raw_Devices(&rawDevices, &numDevices)
            NSLog("[MTPMonitor] LIBMTP_Detect_Raw_Devices ret=\(ret) numDevices=\(numDevices)")

            // No MTP device visible yet — phone may still be switching to MTP mode.
            // Poll every 1s for up to 30s waiting for it to appear.
            if ret == LIBMTP_ERROR_NO_DEVICE_ATTACHED || numDevices == 0 {
                rawDevices?.deallocate()
                if pollCount < 30 {
                    NSLog("[MTPMonitor] no MTP device yet, polling again in 1s (poll \(pollCount+1)/30)")
                    DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.0) {
                        self.scanForNewMTPDevices(pollCount: pollCount + 1)
                    }
                } else {
                    NSLog("[MTPMonitor] gave up waiting for MTP device after 30s")
                    self.sessionLock.lock(); self.isPolling = false; self.sessionLock.unlock()
                }
                return
            }

            guard ret == LIBMTP_ERROR_NONE, let devices = rawDevices, numDevices > 0 else {
                rawDevices?.deallocate()
                self.sessionLock.lock(); self.isPolling = false; self.sessionLock.unlock()
                return
            }
            defer { rawDevices?.deallocate() }

            for i in 0..<Int(numDevices) {
                let raw = devices.advanced(by: i)
                let identifier = "\(raw.pointee.bus_location):\(raw.pointee.devnum)"
                NSLog("[MTPMonitor] detected device \(i): id=\(identifier) VID=\(raw.pointee.device_entry.vendor_id) PID=\(raw.pointee.device_entry.product_id)")

                self.sessionLock.lock()
                let alreadyOpen = self.sessions[identifier] != nil
                self.sessionLock.unlock()
                if alreadyOpen {
                    NSLog("[MTPMonitor] device \(identifier) already open, skipping")
                    continue
                }

                let busLocation = raw.pointee.bus_location
                let devnum      = raw.pointee.devnum
                self.openDeviceWithRetry(busLocation: busLocation, devnum: devnum,
                                         identifier: identifier, retryCount: 0)
            }

            // Poll chain complete — allow a fresh scan on next plug-in event
            self.sessionLock.lock(); self.isPolling = false; self.sessionLock.unlock()
        }
    }

    /// Tries to open a specific MTP device. If the open fails (device not ready),
    /// retries with exponential backoff, re-detecting each time so the devnum can
    /// change after an Android MTP-mode reconnect.
    private func openDeviceWithRetry(busLocation: UInt32, devnum: UInt8,
                                      identifier: String, retryCount: Int) {
        // Max 6 retries: delays 0.5, 1, 2, 4, 4, 4 s → up to ~15.5 s total
        let maxRetries = 6

        // Guard: stop if already opened by a concurrent path
        sessionLock.lock()
        let alreadyOpen = sessions[identifier] != nil
        sessionLock.unlock()
        if alreadyOpen { return }

        // Re-detect to get a fresh raw_device pointer (devnum may change after reconnect)
        var rawDevices: UnsafeMutablePointer<LIBMTP_raw_device_struct>?
        var numDevices: Int32 = 0
        let ret = LIBMTP_Detect_Raw_Devices(&rawDevices, &numDevices)
        defer { rawDevices?.deallocate() }

        var matchedRaw: UnsafeMutablePointer<LIBMTP_raw_device_struct>? = nil
        var matchedIdentifier = identifier

        if ret == LIBMTP_ERROR_NONE, let devs = rawDevices, numDevices > 0 {
            for i in 0..<Int(numDevices) {
                let raw = devs.advanced(by: i)
                // Match by bus_location; devnum can change after MTP reconnect
                if raw.pointee.bus_location == busLocation {
                    matchedRaw = raw
                    matchedIdentifier = "\(raw.pointee.bus_location):\(raw.pointee.devnum)"
                    break
                }
            }
        }

        // If the device disappeared from detection entirely, retry unless we've hit the limit
        guard let raw = matchedRaw else {
            NSLog("[MTPMonitor] openDeviceWithRetry[\(retryCount)]: bus=\(busLocation) not found in detection (ret=\(ret) numDevices=\(numDevices))")
            if retryCount < maxRetries {
                let delay = min(0.5 * pow(2.0, Double(retryCount)), 4.0)
                NSLog("[MTPMonitor] scheduling retry \(retryCount+1) in \(delay)s")
                DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + delay) {
                    self.openDeviceWithRetry(busLocation: busLocation, devnum: devnum,
                                             identifier: identifier, retryCount: retryCount + 1)
                }
            }
            return
        }

        // Check again with possibly updated identifier
        sessionLock.lock()
        let alreadyOpen2 = sessions[matchedIdentifier] != nil
        sessionLock.unlock()
        if alreadyOpen2 { return }

        let device = MTPDevice(busNumber: busLocation, deviceNumber: UInt32(raw.pointee.devnum))
        let session = MTPSession(device: device)

        NSLog("[MTPMonitor] openDeviceWithRetry[\(retryCount)]: calling session.open for \(matchedIdentifier)")
        guard session.open(rawDevice: raw) else {
            NSLog("[MTPMonitor] openDeviceWithRetry[\(retryCount)]: session.open FAILED for \(matchedIdentifier)")
            if retryCount < maxRetries {
                let delay = min(0.5 * pow(2.0, Double(retryCount)), 4.0)
                NSLog("[MTPMonitor] scheduling retry \(retryCount+1) in \(delay)s")
                DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + delay) {
                    self.openDeviceWithRetry(busLocation: busLocation, devnum: devnum,
                                             identifier: identifier, retryCount: retryCount + 1)
                }
            }
            return
        }
        NSLog("[MTPMonitor] openDeviceWithRetry[\(retryCount)]: session.open SUCCESS for \(matchedIdentifier)")

        // Opened successfully — register immediately to block concurrent attempts
        sessionLock.lock()
        sessions[matchedIdentifier] = session
        sessionLock.unlock()

        session.fetchDeviceInfo { friendly, mfr, model, serial in
            device.friendlyName = friendly
            device.manufacturer = mfr
            device.modelName    = model
            device.serialNumber = serial

            session.fetchStorages { storages in
                device.storages = storages
                NSLog("[MTPMonitor] device ready: \(matchedIdentifier) storages=\(storages.count), firing onDeviceAttached")
                self.onDeviceAttached?(device, session)
            }
        }
    }

    private func scanForRemovedMTPDevices() {
        DispatchQueue.global(qos: .userInitiated).async {
            var rawDevices: UnsafeMutablePointer<LIBMTP_raw_device_struct>?
            var numDevices: Int32 = 0
            let ret = LIBMTP_Detect_Raw_Devices(&rawDevices, &numDevices)
            defer { rawDevices?.deallocate() }

            // Build the set of still-present device identifiers
            var presentIdentifiers = Set<String>()
            if ret == LIBMTP_ERROR_NONE, let devices = rawDevices, numDevices > 0 {
                for i in 0..<Int(numDevices) {
                    let raw = devices.advanced(by: i)
                    presentIdentifiers.insert("\(raw.pointee.bus_location):\(raw.pointee.devnum)")
                }
            }

            self.sessionLock.lock()
            let removedIdentifiers = self.sessions.keys.filter { !presentIdentifiers.contains($0) }
            for id in removedIdentifiers {
                self.sessions[id]?.close()
                self.sessions.removeValue(forKey: id)
            }
            self.sessionLock.unlock()

            for id in removedIdentifiers {
                DispatchQueue.main.async { self.onDeviceDetached?(id) }
            }
        }
    }

    // MARK: - Session Access

    func session(for device: MTPDevice) -> MTPSession? {
        sessionLock.lock()
        defer { sessionLock.unlock() }
        return sessions[device.identifier]
    }
}
