import Foundation

/// Wraps a LIBMTP_mtpdevice_t pointer and serializes all libmtp calls
/// onto a dedicated background queue (libmtp is not thread-safe).
class MTPSession {

    let device: MTPDevice
    private var mtpDevice: UnsafeMutablePointer<LIBMTP_mtpdevice_t>?
    private let queue: DispatchQueue

    init(device: MTPDevice) {
        self.device = device
        self.queue = DispatchQueue(label: "com.afilemanager.mtp.\(device.identifier)", qos: .userInitiated)
    }

    // MARK: - Open / Close

    func open(rawDevice: UnsafeMutablePointer<LIBMTP_raw_device_struct>) -> Bool {
        var result = false
        queue.sync {
            if let ptr = LIBMTP_Open_Raw_Device_Uncached(rawDevice) {
                mtpDevice = ptr
                result = true
            }
        }
        return result
    }

    func close() {
        queue.sync {
            if let ptr = mtpDevice {
                LIBMTP_Release_Device(ptr)
                mtpDevice = nil
            }
        }
    }

    // MARK: - Device Info

    func fetchDeviceInfo(completion: @escaping (String, String, String, String) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else { DispatchQueue.main.async { completion("","","","") }; return }
            let friendly = LIBMTP_Get_Friendlyname(ptr).map { String(cString: $0) } ?? ""
            let mfr      = LIBMTP_Get_Manufacturername(ptr).map { String(cString: $0) } ?? ""
            let model    = LIBMTP_Get_Modelname(ptr).map { String(cString: $0) } ?? ""
            let serial   = LIBMTP_Get_Serialnumber(ptr).map { String(cString: $0) } ?? ""
            DispatchQueue.main.async { completion(friendly, mfr, model, serial) }
        }
    }

    func fetchStorages(completion: @escaping ([MTPStorage]) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else { DispatchQueue.main.async { completion([]) }; return }
            LIBMTP_Get_Storage(ptr, LIBMTP_STORAGE_SORTBY_NOTSORTED)
            var storages: [MTPStorage] = []
            var s = ptr.pointee.storage
            while let storage = s {
                let desc  = storage.pointee.StorageDescription.map { String(cString: $0) } ?? ""
                let volId = storage.pointee.VolumeIdentifier.map { String(cString: $0) } ?? ""
                storages.append(MTPStorage(
                    storageId: storage.pointee.id,
                    storageDescription: desc,
                    volumeIdentifier: volId,
                    maxCapacity: storage.pointee.MaxCapacity,
                    freeSpace: storage.pointee.FreeSpaceInBytes
                ))
                s = storage.pointee.next
            }
            DispatchQueue.main.async { completion(storages) }
        }
    }

    // MARK: - File Listing

    func listFiles(storageId: UInt32, parentId: UInt32, completion: @escaping ([AndroidFile]) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else { DispatchQueue.main.async { completion([]) }; return }
            var files: [AndroidFile] = []
            var node = LIBMTP_Get_Files_And_Folders(ptr, storageId, parentId)
            while let file = node {
                files.append(AndroidFile(from: file.pointee, storageId: storageId))
                let next = file.pointee.next
                LIBMTP_destroy_file_t(file)
                node = next
            }
            files.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            DispatchQueue.main.async { completion(files) }
        }
    }

    // MARK: - Download

    func downloadFile(objectId: UInt32,
                      toPath localPath: String,
                      progress: @escaping (UInt64, UInt64) -> Void,
                      completion: @escaping (Bool, String) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else {
                DispatchQueue.main.async { completion(false, "No device") }; return
            }
            // Wrap Swift closure in a C-compatible callback via a box
            typealias ProgressBox = (UInt64, UInt64) -> Void
            let box = Unmanaged.passRetained(progress as AnyObject)
            let result = LIBMTP_Get_File_To_File(ptr, objectId, localPath, { sent, total, data in
                guard let data = data else { return 0 }
                let cb = Unmanaged<AnyObject>.fromOpaque(data).takeUnretainedValue() as! ProgressBox
                DispatchQueue.main.async { cb(sent, total) }
                return 0
            }, box.toOpaque())
            box.release()
            let ok = (result == 0)
            let errMsg = ok ? "" : self.popErrorString(ptr)
            DispatchQueue.main.async { completion(ok, errMsg) }
        }
    }

    // MARK: - Upload

    func uploadFile(fromPath localPath: String,
                    parentId: UInt32,
                    storageId: UInt32,
                    progress: @escaping (UInt64, UInt64) -> Void,
                    completion: @escaping (Bool, String) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else {
                DispatchQueue.main.async { completion(false, "No device") }; return
            }
            let result = self.sendFile(ptr: ptr, localPath: localPath, parentId: parentId,
                                        storageId: storageId, progress: progress)
            let ok = (result == 0)
            let errMsg = ok ? "" : self.popErrorString(ptr)
            DispatchQueue.main.async { completion(ok, errMsg) }
        }
    }

    // MARK: - Create Folder

    func createFolder(name: String,
                      parentId: UInt32,
                      storageId: UInt32,
                      completion: @escaping (UInt32, String) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else {
                DispatchQueue.main.async { completion(0, "No device") }; return
            }
            let namePtr = strdup(name)
            defer { free(namePtr) }
            let newId = LIBMTP_Create_Folder(ptr, namePtr, parentId, storageId)
            let errMsg = newId == 0 ? self.popErrorString(ptr) : ""
            DispatchQueue.main.async { completion(newId, errMsg) }
        }
    }

    // MARK: - Upload Folder (recursive)

    /// Uploads a local directory tree to the device under `parentId`.
    /// Progress reports the bytes of each individual file as it transfers.
    func uploadFolder(fromPath localPath: String,
                      parentId: UInt32,
                      storageId: UInt32,
                      progress: @escaping (UInt64, UInt64) -> Void,
                      completion: @escaping (Bool, String) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else {
                DispatchQueue.main.async { completion(false, "No device") }; return
            }
            let folderName = URL(fileURLWithPath: localPath).lastPathComponent
            let namePtr = strdup(folderName)
            defer { free(namePtr) }
            let newFolderId = LIBMTP_Create_Folder(ptr, namePtr, parentId, storageId)
            guard newFolderId != 0 else {
                let errMsg = self.popErrorString(ptr)
                DispatchQueue.main.async { completion(false, errMsg) }
                return
            }

            let ok = self.uploadDirectoryContents(ptr: ptr, localPath: localPath,
                                                   parentId: newFolderId, storageId: storageId,
                                                   progress: progress)
            let errMsg = ok ? "" : self.popErrorString(ptr)
            DispatchQueue.main.async { completion(ok, errMsg) }
        }
    }

    /// Recursively uploads directory contents. Must be called on `queue`.
    private func uploadDirectoryContents(ptr: UnsafeMutablePointer<LIBMTP_mtpdevice_t>,
                                          localPath: String,
                                          parentId: UInt32,
                                          storageId: UInt32,
                                          progress: @escaping (UInt64, UInt64) -> Void) -> Bool {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: localPath) else { return true }
        for entry in entries {
            let entryPath = (localPath as NSString).appendingPathComponent(entry)
            var isDir: ObjCBool = false
            fm.fileExists(atPath: entryPath, isDirectory: &isDir)
            if isDir.boolValue {
                let childNamePtr = strdup(entry)
                defer { free(childNamePtr) }
                let childId = LIBMTP_Create_Folder(ptr, childNamePtr, parentId, storageId)
                guard childId != 0 else { return false }
                if !uploadDirectoryContents(ptr: ptr, localPath: entryPath, parentId: childId,
                                             storageId: storageId, progress: progress) {
                    return false
                }
            } else {
                if sendFile(ptr: ptr, localPath: entryPath, parentId: parentId,
                            storageId: storageId, progress: progress) != 0 {
                    return false
                }
            }
        }
        return true
    }

    /// Sends a single file. Must be called on `queue`.
    private func sendFile(ptr: UnsafeMutablePointer<LIBMTP_mtpdevice_t>,
                           localPath: String,
                           parentId: UInt32,
                           storageId: UInt32,
                           progress: @escaping (UInt64, UInt64) -> Void) -> Int32 {
        let fileInfo = UnsafeMutablePointer<LIBMTP_file_struct>.allocate(capacity: 1)
        fileInfo.initialize(to: LIBMTP_file_struct())
        defer { fileInfo.deinitialize(count: 1); fileInfo.deallocate() }

        let url = URL(fileURLWithPath: localPath)
        let attrs = try? FileManager.default.attributesOfItem(atPath: localPath)
        fileInfo.pointee.item_id    = 0
        fileInfo.pointee.parent_id  = parentId
        fileInfo.pointee.storage_id = storageId
        fileInfo.pointee.filesize   = (attrs?[.size] as? UInt64) ?? 0
        fileInfo.pointee.filetype   = LIBMTP_FILETYPE_UNKNOWN
        fileInfo.pointee.next       = nil
        let namePtr = strdup(url.lastPathComponent)
        fileInfo.pointee.filename = namePtr
        defer { free(namePtr) }

        typealias ProgressBox = (UInt64, UInt64) -> Void
        let box = Unmanaged.passRetained(progress as AnyObject)
        let result = LIBMTP_Send_File_From_File(ptr, localPath, fileInfo, { sent, total, data in
            guard let data = data else { return 0 }
            let cb = Unmanaged<AnyObject>.fromOpaque(data).takeUnretainedValue() as! ProgressBox
            DispatchQueue.main.async { cb(sent, total) }
            return 0
        }, box.toOpaque())
        box.release()
        return result
    }

    // MARK: - Delete

    func deleteObject(objectId: UInt32, completion: @escaping (Bool, String) -> Void) {
        queue.async {
            guard let ptr = self.mtpDevice else {
                DispatchQueue.main.async { completion(false, "No device") }; return
            }
            let result = LIBMTP_Delete_Object(ptr, objectId)
            let ok = (result == 0)
            let errMsg = ok ? "" : self.popErrorString(ptr)
            DispatchQueue.main.async { completion(ok, errMsg) }
        }
    }

    // MARK: - Helpers

    private func popErrorString(_ ptr: UnsafeMutablePointer<LIBMTP_mtpdevice_t>) -> String {
        var msg = ""
        var err = LIBMTP_Get_Errorstack(ptr)
        while let e = err {
            msg += String(cString: e.pointee.error_text)
            err = e.pointee.next
        }
        LIBMTP_Clear_Errorstack(ptr)
        return msg
    }
}
