import Foundation

var pass = 0; var fail = 0
func assertEqual<T: Equatable>(_ a: T, _ b: T, _ msg: String = "", file: String = #file, line: Int = #line) {
    if a == b { pass += 1 } else { fail += 1; print("FAIL [\((file as NSString).lastPathComponent):\(line)] \(msg.isEmpty ? "" : msg+": ")\(a) != \(b)") }
}
func assertTrue(_ c: Bool, _ msg: String = "", file: String = #file, line: Int = #line) {
    if c { pass += 1 } else { fail += 1; print("FAIL [\((file as NSString).lastPathComponent):\(line)] \(msg.isEmpty ? "Expected true" : msg)") }
}

// ─── Inline FileFormatter ──────────────────────────────────────────────────────
func formatSize(_ bytes: UInt64) -> String {
    if bytes == 0 { return "0 B" }
    let units = ["B","KB","MB","GB","TB"]
    var v = Double(bytes); var i = 0
    while v >= 1024 && i < units.count-1 { v /= 1024; i += 1 }
    if i == 0 { return "\(bytes) B" }
    return v >= 100 ? String(format:"%.0f %@",v,units[i]) : String(format:"%.1f %@",v,units[i])
}

func formatDate(_ date: Date?) -> String {
    guard let date = date else { return "" }
    let age = Date().timeIntervalSince(date)
    if age < 60*60*24*7 {
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: Date())
    }
    if age < 60*60*24*365 {
        let f = DateFormatter(); f.dateFormat = "MMM d, HH:mm"; return f.string(from: date)
    }
    let f = DateFormatter(); f.dateFormat = "MMM d, yyyy"; return f.string(from: date)
}

// ─── Tests ────────────────────────────────────────────────────────────────────
func testFormatSizeZero()      { assertEqual(formatSize(0), "0 B") }
func testFormatSizeBytes()     { assertEqual(formatSize(500), "500 B"); assertEqual(formatSize(1023), "1023 B") }
func testFormatSizeKB()        { assertEqual(formatSize(1024), "1.0 KB"); assertEqual(formatSize(100*1024), "100 KB") }
func testFormatSizeMB()        { assertEqual(formatSize(1024*1024), "1.0 MB"); assertEqual(formatSize(1024*1024*5), "5.0 MB") }
func testFormatSizeGB()        { assertEqual(formatSize(1024*1024*1024), "1.0 GB") }
func testFormatSizeTB()        { assertEqual(formatSize(1024*1024*1024*1024), "1.0 TB") }
func testFormatSizeBoundary()  { assertEqual(formatSize(1023), "1023 B"); assertEqual(formatSize(1024), "1.0 KB") }
func testFormatDateNil()       { assertEqual(formatDate(nil), "") }
func testFormatDateRecent() {
    let r = formatDate(Date(timeIntervalSinceNow: -60))
    assertTrue(!r.isEmpty, "recent date should not be empty: '\(r)'")
}
func testFormatDateOldYear() {
    let d = Date(timeIntervalSinceNow: -(60*60*24*365*2))
    let r = formatDate(d)
    let year = Calendar.current.component(.year, from: d)
    assertTrue(r.contains(String(year)), "old date should show year \(year): '\(r)'")
}
func testFormatSizeLargeValue() {
    let big: UInt64 = 128 * 1024 * 1024 * 1024  // 128 GB
    let r = formatSize(big)
    assertTrue(r.contains("GB"), "128 GB should contain 'GB': '\(r)'")
}
func testFormatSize15MB() {
    let r = formatSize(UInt64(15.5 * 1024 * 1024))
    assertTrue(r.contains("MB"), "15.5 MB should contain 'MB': '\(r)'")
}

testFormatSizeZero(); testFormatSizeBytes(); testFormatSizeKB(); testFormatSizeMB()
testFormatSizeGB(); testFormatSizeTB(); testFormatSizeBoundary()
testFormatDateNil(); testFormatDateRecent(); testFormatDateOldYear()
testFormatSizeLargeValue(); testFormatSize15MB()

print("\n=== FileFormatterTests: \(pass) passed, \(fail) failed ===")
exit(fail > 0 ? 1 : 0)
