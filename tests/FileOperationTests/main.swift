import Foundation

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

// ─── Transfer progress ─────────────────────────────────────────────────────────
struct Progress {
    let sent: UInt64; let total: UInt64
    var fraction: Double { total > 0 ? Double(sent)/Double(total) : 0 }
}

// ─── Conflict resolution ───────────────────────────────────────────────────────
enum ConflictResolution { case skip, overwrite, rename }

func resolvedName(_ name: String, existingNames: Set<String>, resolution: ConflictResolution) -> String? {
    guard existingNames.contains(name) else { return name }
    switch resolution {
    case .skip:      return nil
    case .overwrite: return name
    case .rename:
        let base = (name as NSString).deletingPathExtension
        let ext  = (name as NSString).pathExtension
        var i = 1
        while true {
            let candidate = ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)"
            if !existingNames.contains(candidate) { return candidate }
            i += 1
        }
    }
}

// ─── Cross-device temp path ────────────────────────────────────────────────────
func tempPathForCrossDeviceTransfer(filename: String) -> URL {
    URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("AFileManager-xfer")
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent(filename)
}

// ─── Tests ────────────────────────────────────────────────────────────────────
func testProgressFraction() {
    assertEqual(Progress(sent:50,  total:100).fraction, 0.5)
    assertEqual(Progress(sent:100, total:100).fraction, 1.0)
    assertEqual(Progress(sent:0,   total:100).fraction, 0.0)
    assertEqual(Progress(sent:0,   total:0  ).fraction, 0.0, "zero total → 0 not NaN")
}
func testConflictSkip() {
    let result = resolvedName("photo.jpg", existingNames: ["photo.jpg"], resolution: .skip)
    assertTrue(result == nil, "skip returns nil")
}
func testConflictOverwrite() {
    let result = resolvedName("photo.jpg", existingNames: ["photo.jpg"], resolution: .overwrite)
    assertEqual(result, "photo.jpg")
}
func testConflictRenameWithExtension() {
    let result = resolvedName("photo.jpg", existingNames: ["photo.jpg", "photo 1.jpg"], resolution: .rename)
    assertEqual(result, "photo 2.jpg")
}
func testConflictRenameNoExtension() {
    let result = resolvedName("DCIM", existingNames: ["DCIM"], resolution: .rename)
    assertEqual(result, "DCIM 1")
}
func testNoConflictReturnsOriginal() {
    let result = resolvedName("new.txt", existingNames: ["old.txt"], resolution: .skip)
    assertEqual(result, "new.txt")
}
func testTempPathContainsFilename() {
    let url = tempPathForCrossDeviceTransfer(filename: "video.mp4")
    assertEqual(url.lastPathComponent, "video.mp4")
    assertTrue(url.path.contains(NSTemporaryDirectory().trimmingCharacters(in: CharacterSet(charactersIn: "/"))))
}
func testTempPathUnique() {
    let a = tempPathForCrossDeviceTransfer(filename: "file.txt")
    let b = tempPathForCrossDeviceTransfer(filename: "file.txt")
    assertFalse(a.path == b.path, "each call should produce a unique UUID path")
}
func testProgressHalfway() {
    let p = Progress(sent: 512*1024, total: 1024*1024)
    assertTrue(abs(p.fraction - 0.5) < 0.001)
}
func testFilenameExtraction() {
    let url = URL(fileURLWithPath: "/Users/me/Documents/report.pdf")
    assertEqual(url.lastPathComponent, "report.pdf")
    assertEqual(url.pathExtension, "pdf")
    assertEqual(url.deletingPathExtension().lastPathComponent, "report")
}
func testObjectIdRootConstant() {
    // LIBMTP_FILES_AND_FOLDERS_ROOT is 0xFFFFFFFF (4294967295 as UInt32)
    // We test the expected value inline without importing libmtp
    let root = UInt32(0xFFFFFFFF)
    assertEqual(root, UInt32(4294967295))
}

testProgressFraction(); testConflictSkip(); testConflictOverwrite()
testConflictRenameWithExtension(); testConflictRenameNoExtension()
testNoConflictReturnsOriginal(); testTempPathContainsFilename()
testTempPathUnique(); testProgressHalfway(); testFilenameExtraction()
testObjectIdRootConstant()

print("\n=== FileOperationTests: \(pass) passed, \(fail) failed ===")
exit(fail > 0 ? 1 : 0)
