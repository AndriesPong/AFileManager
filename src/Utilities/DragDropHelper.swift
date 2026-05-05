import AppKit
import Foundation

/// NSFilePromiseProvider subclass carrying Android file metadata for drag-out.
class AndroidFilePromiseProvider: NSFilePromiseProvider {
    var androidFile: AndroidFile?
    var device: MTPDevice?
    var storage: MTPStorage?
}

enum DragDropHelper {

    static let mtpFilePasteboardType = NSPasteboard.PasteboardType("com.afilemanager.mtpfile")

    static func makeFilePromiseProviders(files: [AndroidFile],
                                         device: MTPDevice,
                                         storage: MTPStorage,
                                         delegate: NSFilePromiseProviderDelegate) -> [AndroidFilePromiseProvider] {
        return files.map { file in
            let uti = file.isDirectory ? "public.folder" : utiForName(file.name)
            let provider = AndroidFilePromiseProvider(fileType: uti, delegate: delegate)
            provider.androidFile = file
            provider.device  = device
            provider.storage = storage
            return provider
        }
    }

    private static func utiForName(_ name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg": return "public.jpeg"
        case "png":  return "public.png"
        case "mp4":  return "public.mpeg-4"
        case "mp3":  return "public.mp3"
        case "pdf":  return "com.adobe.pdf"
        case "txt":  return "public.plain-text"
        case "zip":  return "public.zip-archive"
        default:     return "public.data"
        }
    }

    /// Write cross-device drag info to a pasteboard.
    static func writeToPasteboard(_ pasteboard: NSPasteboard,
                                   files: [AndroidFile],
                                   device: MTPDevice,
                                   storage: MTPStorage) {
        pasteboard.clearContents()
        let items: [[String: Any]] = files.map { f in
            ["objectId": f.objectId, "storageId": f.storageId,
             "name": f.name, "isDirectory": f.isDirectory,
             "deviceId": device.identifier]
        }
        if let data = try? JSONSerialization.data(withJSONObject: items) {
            pasteboard.setData(data, forType: mtpFilePasteboardType)
        }
    }

    struct DragItem {
        let objectId: UInt32
        let storageId: UInt32
        let name: String
        let isDirectory: Bool
        let deviceIdentifier: String
    }

    static func readFromPasteboard(_ pasteboard: NSPasteboard) -> [DragItem]? {
        guard let data = pasteboard.data(forType: mtpFilePasteboardType),
              let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return nil }
        return items.compactMap { item in
            guard let oid = item["objectId"] as? UInt32,
                  let sid = item["storageId"] as? UInt32,
                  let name = item["name"] as? String,
                  let devId = item["deviceId"] as? String else { return nil }
            let isDir = item["isDirectory"] as? Bool ?? false
            return DragItem(objectId: oid, storageId: sid, name: name, isDirectory: isDir, deviceIdentifier: devId)
        }
    }
}
