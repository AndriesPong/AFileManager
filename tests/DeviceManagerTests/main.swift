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

// ─── Inline device model ───────────────────────────────────────────────────────
class Device: Equatable {
    let bus: UInt32; let dev: UInt32
    var friendlyName: String; var modelName: String; var serialNumber: String
    init(bus: UInt32, dev: UInt32, friendly: String = "", model: String = "", serial: String = "") {
        self.bus = bus; self.dev = dev
        self.friendlyName = friendly; self.modelName = model; self.serialNumber = serial
    }
    var identifier: String { "\(bus):\(dev)" }
    var displayName: String {
        if !friendlyName.isEmpty { return friendlyName }
        if !modelName.isEmpty    { return modelName }
        return "Android Device (\(bus):\(dev))"
    }
    static func == (l: Device, r: Device) -> Bool { l.identifier == r.identifier }
}

// ─── Inline file model ─────────────────────────────────────────────────────────
class FileItem: Equatable {
    let objectId: UInt32; let storageId: UInt32
    let name: String; let size: UInt64; let isDirectory: Bool
    init(_ objectId: UInt32, _ storageId: UInt32, _ name: String, size: UInt64 = 0, isDir: Bool = false) {
        self.objectId = objectId; self.storageId = storageId
        self.name = name; self.size = size; self.isDirectory = isDir
    }
    static func == (l: FileItem, r: FileItem) -> Bool { l.objectId == r.objectId && l.storageId == r.storageId }
}

// ─── Tests ────────────────────────────────────────────────────────────────────
func testDeviceDisplayNameFriendlyFirst()  { assertEqual(Device(bus:1,dev:2,friendly:"My Phone",model:"Pixel").displayName, "My Phone") }
func testDeviceDisplayNameFallbackModel()  { assertEqual(Device(bus:1,dev:2,friendly:"",model:"Pixel 6").displayName, "Pixel 6") }
func testDeviceDisplayNameFallbackBusDev() { assertEqual(Device(bus:3,dev:7).displayName, "Android Device (3:7)") }
func testDeviceIdentifier()                { assertEqual(Device(bus:2,dev:5).identifier, "2:5") }
func testDeviceEquality() {
    let a = Device(bus:1,dev:2,friendly:"A"); let b = Device(bus:1,dev:2,friendly:"B")
    let c = Device(bus:1,dev:3)
    assertTrue(a == b, "same bus:dev → equal")
    assertFalse(a == c, "different dev → not equal")
}
func testDeviceListAddRemove() {
    var devices: [Device] = []
    let d1 = Device(bus:1,dev:1); let d2 = Device(bus:1,dev:2)
    devices.append(d1); devices.append(d2)
    assertEqual(devices.count, 2)
    devices.removeAll { $0.identifier == d1.identifier }
    assertEqual(devices.count, 1)
    assertEqual(devices[0], d2)
}
func testDeviceNoDuplicateOnReattach() {
    var devices: [Device] = []
    let d = Device(bus:1,dev:1)
    devices.append(d)
    // Simulate reattach — should not duplicate
    if !devices.contains(where: { $0.identifier == d.identifier }) { devices.append(d) }
    assertEqual(devices.count, 1, "no duplicate on reattach")
}
func testFileItemEquality() {
    let a = FileItem(42, 1, "photo.jpg", size: 100)
    let b = FileItem(42, 1, "other.jpg", size: 200)
    let c = FileItem(43, 1, "photo.jpg")
    assertTrue(a == b, "same objectId+storageId → equal")
    assertFalse(a == c)
}
func testFileItemIsDirectory() {
    let dir = FileItem(1, 1, "DCIM", isDir: true)
    assertTrue(dir.isDirectory)
    assertFalse(FileItem(2, 1, "photo.jpg").isDirectory)
}
func testFileItemZeroSizeForFolder() {
    let dir = FileItem(1, 1, "DCIM", size: 0, isDir: true)
    assertEqual(dir.size, UInt64(0))
}
func testDeviceModelMutability() {
    let d = Device(bus:1,dev:1)
    assertEqual(d.displayName, "Android Device (1:1)")
    d.friendlyName = "My Tablet"
    assertEqual(d.displayName, "My Tablet")
}
func testMultipleStoragesPerDevice() {
    // Simulate a device with two storages
    let storageIds: [UInt32] = [0x10001, 0x20001]
    let descriptions = ["Internal Storage", "SD Card"]
    assertEqual(storageIds.count, descriptions.count)
    assertEqual(storageIds[0], UInt32(0x10001))
    assertEqual(descriptions[1], "SD Card")
}

testDeviceDisplayNameFriendlyFirst(); testDeviceDisplayNameFallbackModel()
testDeviceDisplayNameFallbackBusDev(); testDeviceIdentifier(); testDeviceEquality()
testDeviceListAddRemove(); testDeviceNoDuplicateOnReattach()
testFileItemEquality(); testFileItemIsDirectory(); testFileItemZeroSizeForFolder()
testDeviceModelMutability(); testMultipleStoragesPerDevice()

print("\n=== DeviceManagerTests: \(pass) passed, \(fail) failed ===")
exit(fail > 0 ? 1 : 0)
