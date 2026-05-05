import Foundation

/// Represents one MTP storage volume on a device (e.g. "Internal Storage", "SD Card")
class MTPStorage: NSObject {
    let storageId: UInt32
    var storageDescription: String
    var volumeIdentifier: String
    var maxCapacity: UInt64
    var freeSpace: UInt64

    init(storageId: UInt32,
         storageDescription: String,
         volumeIdentifier: String = "",
         maxCapacity: UInt64 = 0,
         freeSpace: UInt64 = 0) {
        self.storageId = storageId
        self.storageDescription = storageDescription
        self.volumeIdentifier = volumeIdentifier
        self.maxCapacity = maxCapacity
        self.freeSpace = freeSpace
    }

    var displayName: String {
        storageDescription.isEmpty ? "Storage \(storageId)" : storageDescription
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? MTPStorage else { return false }
        return storageId == other.storageId
    }

    override var hash: Int { Int(storageId) }
}
