import Foundation

enum MTPFileError: Error, LocalizedError {
    case noSession
    case transferFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noSession:               return "Device session not available"
        case .transferFailed(let msg): return "Transfer failed: \(msg)"
        case .cancelled:               return "Operation cancelled"
        }
    }
}

struct TransferProgress {
    let bytesSent: UInt64
    let totalBytes: UInt64
    let filename: String
    var fraction: Double { totalBytes > 0 ? Double(bytesSent) / Double(totalBytes) : 0 }
}

/// High-level file operations built on top of MTPSession
class MTPFileOperation {

    static let shared = MTPFileOperation()
    private let monitor = MTPDeviceMonitor.shared

    // MARK: - List

    func listFiles(device: MTPDevice,
                   storage: MTPStorage,
                   parentId: UInt32 = LIBMTP_FILES_AND_FOLDERS_ROOT,
                   completion: @escaping ([AndroidFile]) -> Void) {
        guard let session = monitor.session(for: device) else { completion([]); return }
        session.listFiles(storageId: storage.storageId, parentId: parentId, completion: completion)
    }

    // MARK: - Download (Android → Mac)

    func downloadFile(device: MTPDevice,
                      file: AndroidFile,
                      toDirectory destDir: URL,
                      progress: @escaping (TransferProgress) -> Void,
                      completion: @escaping (Result<URL, MTPFileError>) -> Void) {
        guard let session = monitor.session(for: device) else {
            completion(.failure(.noSession)); return
        }
        let destURL = destDir.appendingPathComponent(file.name)
        session.downloadFile(objectId: file.objectId, toPath: destURL.path, progress: { sent, total in
            progress(TransferProgress(bytesSent: sent, totalBytes: total, filename: file.name))
        }, completion: { ok, errMsg in
            ok ? completion(.success(destURL)) : completion(.failure(.transferFailed(errMsg)))
        })
    }

    // MARK: - Upload (Mac → Android)

    func uploadFile(device: MTPDevice,
                    storage: MTPStorage,
                    localURL: URL,
                    parentId: UInt32,
                    progress: @escaping (TransferProgress) -> Void,
                    completion: @escaping (Result<Void, MTPFileError>) -> Void) {
        guard let session = monitor.session(for: device) else {
            completion(.failure(.noSession)); return
        }
        let name = localURL.lastPathComponent
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: localURL.path, isDirectory: &isDir)
        if isDir.boolValue {
            session.uploadFolder(fromPath: localURL.path, parentId: parentId, storageId: storage.storageId,
                                 progress: { sent, total in
                progress(TransferProgress(bytesSent: sent, totalBytes: total, filename: name))
            }, completion: { ok, errMsg in
                ok ? completion(.success(())) : completion(.failure(.transferFailed(errMsg)))
            })
        } else {
            session.uploadFile(fromPath: localURL.path, parentId: parentId, storageId: storage.storageId,
                               progress: { sent, total in
                progress(TransferProgress(bytesSent: sent, totalBytes: total, filename: name))
            }, completion: { ok, errMsg in
                ok ? completion(.success(())) : completion(.failure(.transferFailed(errMsg)))
            })
        }
    }

    // MARK: - Create Folder

    func createFolder(device: MTPDevice,
                      storage: MTPStorage,
                      name: String,
                      parentId: UInt32,
                      completion: @escaping (Result<Void, MTPFileError>) -> Void) {
        guard let session = monitor.session(for: device) else {
            completion(.failure(.noSession)); return
        }
        session.createFolder(name: name, parentId: parentId, storageId: storage.storageId) { newId, errMsg in
            newId != 0 ? completion(.success(())) : completion(.failure(.transferFailed(errMsg)))
        }
    }

    // MARK: - Delete

    func deleteFile(device: MTPDevice,
                    file: AndroidFile,
                    completion: @escaping (Result<Void, MTPFileError>) -> Void) {
        guard let session = monitor.session(for: device) else {
            completion(.failure(.noSession)); return
        }
        session.deleteObject(objectId: file.objectId) { ok, errMsg in
            ok ? completion(.success(())) : completion(.failure(.transferFailed(errMsg)))
        }
    }
}
