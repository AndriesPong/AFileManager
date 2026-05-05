import Foundation

/// Represents a file or folder on an Android device accessed via MTP.
/// Identified by MTP objectId, not a file path.
class AndroidFile: NSObject {
    let objectId: UInt32
    let parentId: UInt32
    let storageId: UInt32
    let name: String
    let size: UInt64
    let dateModified: Date?
    let fileType: UInt32    // LIBMTP_filetype_t raw value
    let isDirectory: Bool

    var children: [AndroidFile]?
    var isLoaded: Bool = false

    init(objectId: UInt32,
         parentId: UInt32,
         storageId: UInt32,
         name: String,
         size: UInt64 = 0,
         dateModified: Date? = nil,
         fileType: UInt32 = 0,
         isDirectory: Bool = false) {
        self.objectId     = objectId
        self.parentId     = parentId
        self.storageId    = storageId
        self.name         = name
        self.size         = size
        self.dateModified = dateModified
        self.fileType     = fileType
        self.isDirectory  = isDirectory
    }

    /// Convenience init from a LIBMTP_file_struct
    convenience init(from mtpFile: LIBMTP_file_struct, storageId: UInt32) {
        let name    = mtpFile.filename.flatMap { String(cString: $0) } ?? ""
        let isDir   = (mtpFile.filetype == LIBMTP_FILETYPE_FOLDER)
        let date    = mtpFile.modificationdate > 0 ? Date(timeIntervalSince1970: TimeInterval(mtpFile.modificationdate)) : nil
        self.init(
            objectId:     mtpFile.item_id,
            parentId:     mtpFile.parent_id,
            storageId:    storageId,
            name:         name,
            size:         mtpFile.filesize,
            dateModified: date,
            fileType:     mtpFile.filetype.rawValue,
            isDirectory:  isDir
        )
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AndroidFile else { return false }
        return objectId == other.objectId && storageId == other.storageId
    }

    override var hash: Int { Int(objectId) ^ (Int(storageId) << 32) }
}
