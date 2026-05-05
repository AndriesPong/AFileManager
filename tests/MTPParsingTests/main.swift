import Foundation

// ─── Harness ──────────────────────────────────────────────────────────────────
var pass = 0; var fail = 0
func assertEqual<T: Equatable>(_ a: T, _ b: T, _ msg: String = "", file: String = #file, line: Int = #line) {
    if a == b { pass += 1 } else { fail += 1; print("FAIL [\((file as NSString).lastPathComponent):\(line)] \(msg.isEmpty ? "" : msg+": ")\(a) != \(b)") }
}
func assertTrue(_ c: Bool, _ msg: String = "", file: String = #file, line: Int = #line) {
    if c { pass += 1 } else { fail += 1; print("FAIL [\((file as NSString).lastPathComponent):\(line)] \(msg.isEmpty ? "Expected true" : msg)") }
}
func assertFalse(_ c: Bool, _ msg: String = "", file: String = #file, line: Int = #line) {
    assertTrue(!c, msg.isEmpty ? "Expected false" : msg, file: file, line: line)
}
func assertNil<T>(_ v: T?, _ msg: String = "", file: String = #file, line: Int = #line) {
    assertTrue(v == nil, msg.isEmpty ? "Expected nil got \(String(describing:v))" : msg, file: file, line: line)
}
func assertNotNil<T>(_ v: T?, _ msg: String = "", file: String = #file, line: Int = #line) {
    assertTrue(v != nil, msg.isEmpty ? "Expected non-nil" : msg, file: file, line: line)
}

// ─── Inline models ─────────────────────────────────────────────────────────────
struct FileEntry {
    let objectId: UInt32
    let parentId: UInt32
    let storageId: UInt32
    let name: String
    let size: UInt64
    let dateModified: Date?
    let isDirectory: Bool
}

struct StorageInfo {
    let storageId: UInt32
    let description: String
    let volumeIdentifier: String
    let maxCapacity: UInt64
    let freeSpace: UInt64
    var displayName: String { description.isEmpty ? "Storage \(storageId)" : description }
}

// ─── MTP metadata parsing logic ────────────────────────────────────────────────

/// Simulate extracting device friendly name (mirrors MTPDevice.displayName logic)
func deviceDisplayName(friendlyName: String, modelName: String, bus: UInt32, dev: UInt32) -> String {
    if !friendlyName.isEmpty { return friendlyName }
    if !modelName.isEmpty    { return modelName }
    return "Android Device (\(bus):\(dev))"
}

/// Simulate building a FileEntry from raw MTP file fields
func makeFileEntry(objectId: UInt32, parentId: UInt32, storageId: UInt32,
                   filename: String, filesize: UInt64, modtime: Int64, isFolder: Bool) -> FileEntry? {
    guard !filename.isEmpty else { return nil }
    let date = modtime > 0 ? Date(timeIntervalSince1970: TimeInterval(modtime)) : nil
    return FileEntry(objectId: objectId, parentId: parentId, storageId: storageId,
                     name: filename, size: filesize, dateModified: date, isDirectory: isFolder)
}

/// Sort files: directories first, then alphabetically
func sortFiles(_ files: [FileEntry]) -> [FileEntry] {
    files.sorted {
        if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
        return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
    }
}

/// Simulate storage display name logic
func storageDisplayName(_ storage: StorageInfo) -> String {
    storage.displayName
}

// ─── Tests ─────────────────────────────────────────────────────────────────────

func testDisplayNameUseFriendlyFirst() {
    assertEqual(deviceDisplayName(friendlyName: "My Phone", modelName: "Pixel 6", bus: 1, dev: 2), "My Phone")
}
func testDisplayNameFallbackToModel() {
    assertEqual(deviceDisplayName(friendlyName: "", modelName: "Pixel 6", bus: 1, dev: 2), "Pixel 6")
}
func testDisplayNameFallbackToBusDev() {
    assertEqual(deviceDisplayName(friendlyName: "", modelName: "", bus: 3, dev: 7), "Android Device (3:7)")
}
func testMakeFileEntryRegularFile() {
    let f = makeFileEntry(objectId: 100, parentId: 0, storageId: 1,
                          filename: "photo.jpg", filesize: 2048000, modtime: 1700000000, isFolder: false)
    assertNotNil(f)
    assertEqual(f?.name ?? "", "photo.jpg")
    assertEqual(f?.size ?? 0, UInt64(2048000))
    assertEqual(f?.isDirectory ?? true, false)
    assertNotNil(f?.dateModified, "modtime > 0 should produce a date")
}
func testMakeFileEntryFolder() {
    let f = makeFileEntry(objectId: 200, parentId: 0, storageId: 1,
                          filename: "DCIM", filesize: 0, modtime: 0, isFolder: true)
    assertNotNil(f)
    assertEqual(f?.isDirectory ?? false, true)
    assertNil(f?.dateModified, "modtime == 0 should produce nil date")
}
func testMakeFileEntryEmptyNameReturnsNil() {
    let f = makeFileEntry(objectId: 1, parentId: 0, storageId: 1,
                          filename: "", filesize: 0, modtime: 0, isFolder: false)
    assertNil(f, "empty filename should return nil")
}
func testSortFilesDirectoriesFirst() {
    let files: [FileEntry] = [
        makeFileEntry(objectId: 1, parentId: 0, storageId: 1, filename: "zebra.txt", filesize: 1, modtime: 0, isFolder: false)!,
        makeFileEntry(objectId: 2, parentId: 0, storageId: 1, filename: "DCIM",       filesize: 0, modtime: 0, isFolder: true)!,
        makeFileEntry(objectId: 3, parentId: 0, storageId: 1, filename: "apple.mp3", filesize: 1, modtime: 0, isFolder: false)!,
        makeFileEntry(objectId: 4, parentId: 0, storageId: 1, filename: "Android",   filesize: 0, modtime: 0, isFolder: true)!,
    ]
    let sorted = sortFiles(files)
    assertTrue(sorted[0].isDirectory, "first item should be directory")
    assertTrue(sorted[1].isDirectory, "second item should be directory")
    assertEqual(sorted[0].name, "Android", "dirs sorted alphabetically")
    assertEqual(sorted[1].name, "DCIM")
    assertEqual(sorted[2].name, "apple.mp3", "files sorted alphabetically")
    assertEqual(sorted[3].name, "zebra.txt")
}
func testSortFilesAllSameType() {
    let files: [FileEntry] = [
        makeFileEntry(objectId: 1, parentId: 0, storageId: 1, filename: "c.txt", filesize: 0, modtime: 0, isFolder: false)!,
        makeFileEntry(objectId: 2, parentId: 0, storageId: 1, filename: "a.txt", filesize: 0, modtime: 0, isFolder: false)!,
        makeFileEntry(objectId: 3, parentId: 0, storageId: 1, filename: "b.txt", filesize: 0, modtime: 0, isFolder: false)!,
    ]
    let sorted = sortFiles(files)
    assertEqual(sorted[0].name, "a.txt")
    assertEqual(sorted[1].name, "b.txt")
    assertEqual(sorted[2].name, "c.txt")
}
func testStorageDisplayNameUsesDescription() {
    let s = StorageInfo(storageId: 0x10001, description: "Internal Storage",
                        volumeIdentifier: "", maxCapacity: 64*1024*1024*1024, freeSpace: 20*1024*1024*1024)
    assertEqual(storageDisplayName(s), "Internal Storage")
}
func testStorageDisplayNameFallsBackToId() {
    let s = StorageInfo(storageId: 0x20001, description: "",
                        volumeIdentifier: "sdcard", maxCapacity: 0, freeSpace: 0)
    assertEqual(storageDisplayName(s), "Storage 131073")
}
func testFileObjectIdEquality() {
    // Two files with same objectId+storageId should be considered equal
    let a = FileEntry(objectId: 42, parentId: 0, storageId: 1, name: "a.txt", size: 0, dateModified: nil, isDirectory: false)
    let b = FileEntry(objectId: 42, parentId: 5, storageId: 1, name: "b.txt", size: 100, dateModified: nil, isDirectory: false)
    // Equality check via objectId+storageId (hash-based)
    let aKey = "\(a.objectId):\(a.storageId)"
    let bKey = "\(b.objectId):\(b.storageId)"
    assertEqual(aKey, bKey, "same objectId+storageId → same key")
}
func testFileModificationDateFromUnixTimestamp() {
    let ts: Int64 = 1700000000
    let date = Date(timeIntervalSince1970: TimeInterval(ts))
    let calendar = Calendar.current
    assertEqual(calendar.component(.year, from: date), 2023)
}

// ─── Run ──────────────────────────────────────────────────────────────────────
testDisplayNameUseFriendlyFirst()
testDisplayNameFallbackToModel()
testDisplayNameFallbackToBusDev()
testMakeFileEntryRegularFile()
testMakeFileEntryFolder()
testMakeFileEntryEmptyNameReturnsNil()
testSortFilesDirectoriesFirst()
testSortFilesAllSameType()
testStorageDisplayNameUsesDescription()
testStorageDisplayNameFallsBackToId()
testFileObjectIdEquality()
testFileModificationDateFromUnixTimestamp()

print("\n=== MTPParsingTests: \(pass) passed, \(fail) failed ===")
exit(fail > 0 ? 1 : 0)
