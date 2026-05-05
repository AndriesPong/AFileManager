import AppKit

/// NSApplication subclass that disables window state restoration.
/// AppKit calls restoreWindowWithIdentifier before applicationDidFinishLaunching,
/// which would race with DeviceManager startup. Returning false prevents this.
class AFileManagerApp: NSApplication {
    override func restoreWindow(withIdentifier identifier: NSUserInterfaceItemIdentifier,
                                state: NSCoder,
                                completionHandler: @escaping (NSWindow?, Error?) -> Void) -> Bool {
        completionHandler(nil, nil)
        return false
    }
}
