import Foundation

extension Notification.Name {
    static let deviceListDidChange   = Notification.Name("DeviceListDidChange")
    static let deviceDidConnect      = Notification.Name("DeviceDidConnect")
    static let deviceDidDisconnect   = Notification.Name("DeviceDidDisconnect")
}

/// Tracks all connected MTP devices and notifies the UI of changes.
class DeviceManager {

    static let shared = DeviceManager()

    private(set) var devices: [MTPDevice] = []
    private let monitor = MTPDeviceMonitor.shared

    private init() {
        monitor.onDeviceAttached = { [weak self] device, _ in
            DispatchQueue.main.async { self?.handleAttached(device) }
        }
        monitor.onDeviceDetached = { [weak self] identifier in
            DispatchQueue.main.async { self?.handleDetached(identifier) }
        }
    }

    func start() { monitor.start() }
    func stop()  { monitor.stop() }

    private func handleAttached(_ device: MTPDevice) {
        guard !devices.contains(where: { $0.identifier == device.identifier }) else { return }
        devices.append(device)
        NotificationCenter.default.post(name: .deviceDidConnect,    object: device)
        NotificationCenter.default.post(name: .deviceListDidChange, object: self)
    }

    private func handleDetached(_ identifier: String) {
        guard let idx = devices.firstIndex(where: { $0.identifier == identifier }) else { return }
        let device = devices.remove(at: idx)
        NotificationCenter.default.post(name: .deviceDidDisconnect, object: device)
        NotificationCenter.default.post(name: .deviceListDidChange, object: self)
    }
}

// Expose the single monitor instance for file operations
extension MTPDeviceMonitor {
    static let shared = MTPDeviceMonitor()
}
