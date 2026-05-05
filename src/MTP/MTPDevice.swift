import Foundation

enum MTPDeviceState {
    case connected
    case disconnected
    case wrongMode   // device is in charging-only or PTP mode
}

/// Represents a connected Android device accessed via MTP
class MTPDevice: NSObject {
    let busNumber: UInt32
    let deviceNumber: UInt32
    var friendlyName: String
    var manufacturer: String
    var modelName: String
    var serialNumber: String
    var state: MTPDeviceState
    var storages: [MTPStorage]

    // Opaque pointer to the underlying LIBMTP_mtpdevice_t — managed by MTPSession
    var sessionPointer: UnsafeMutableRawPointer?

    init(busNumber: UInt32,
         deviceNumber: UInt32,
         friendlyName: String = "",
         manufacturer: String = "",
         modelName: String = "",
         serialNumber: String = "") {
        self.busNumber = busNumber
        self.deviceNumber = deviceNumber
        self.friendlyName = friendlyName
        self.manufacturer = manufacturer
        self.modelName = modelName
        self.serialNumber = serialNumber
        self.state = .connected
        self.storages = []
    }

    var displayName: String {
        if !friendlyName.isEmpty { return friendlyName }
        if !modelName.isEmpty { return modelName }
        return "Android Device (\(busNumber):\(deviceNumber))"
    }

    /// Stable identifier across sessions
    var identifier: String { "\(busNumber):\(deviceNumber)" }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? MTPDevice else { return false }
        return identifier == other.identifier
    }

    override var hash: Int { identifier.hashValue }
}
