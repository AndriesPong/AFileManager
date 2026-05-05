import AppKit

enum ViewMode { case list, column }

class ToolbarDelegate: NSObject, NSToolbarDelegate {

    var onViewModeToggle: ((ViewMode) -> Void)?
    var onBack: (() -> Void)?

    private var deviceNameLabel: NSTextField?
    private var pathLabel: NSTextField?
    private var backButton: NSButton?
    private var viewSegmentedControl: NSSegmentedControl?

    static let deviceNameItemID = NSToolbarItem.Identifier("DeviceName")
    static let backItemID       = NSToolbarItem.Identifier("Back")
    static let pathItemID       = NSToolbarItem.Identifier("Path")
    static let viewToggleItemID = NSToolbarItem.Identifier("ViewToggle")

    func syncViewMode(_ mode: ViewMode) {
        DispatchQueue.main.async {
            self.viewSegmentedControl?.selectedSegment = mode == .list ? 0 : 1
        }
    }

    func setDevice(_ device: MTPDevice?) {
        DispatchQueue.main.async {
            self.deviceNameLabel?.stringValue = device?.displayName ?? "No Device"
        }
    }

    /// Call whenever the list-view path changes. `segments` is empty at root.
    func setPath(_ segments: [String], canGoBack: Bool) {
        DispatchQueue.main.async {
            self.pathLabel?.stringValue = segments.joined(separator: " › ")
            self.backButton?.isEnabled = canGoBack
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.deviceNameItemID, Self.backItemID, Self.pathItemID, .flexibleSpace, Self.viewToggleItemID]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.deviceNameItemID, Self.backItemID, Self.pathItemID, .flexibleSpace, Self.viewToggleItemID]
    }

    func toolbar(_ toolbar: NSToolbar,
                 itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch itemIdentifier {

        case Self.deviceNameItemID:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Device"
            let label = NSTextField(labelWithString: "No Device")
            label.font = .systemFont(ofSize: 13, weight: .semibold)
            label.setContentHuggingPriority(.required, for: .horizontal)
            item.view = label
            deviceNameLabel = label
            return item

        case Self.backItemID:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Back"
            let btn = NSButton(title: "←", target: self, action: #selector(backClicked))
            btn.bezelStyle = .rounded
            btn.isEnabled = false
            item.view = btn
            backButton = btn
            return item

        case Self.pathItemID:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Path"
            let label = NSTextField(labelWithString: "")
            label.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
            label.textColor = .secondaryLabelColor
            label.lineBreakMode = .byTruncatingHead
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
            label.widthAnchor.constraint(greaterThanOrEqualToConstant: 100).isActive = true
            item.view = label
            pathLabel = label
            return item

        case Self.viewToggleItemID:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "View"
            let seg = NSSegmentedControl(images: [
                NSImage(systemSymbolName: "list.bullet", accessibilityDescription: "List") ?? NSImage(),
                NSImage(systemSymbolName: "square.split.2x1", accessibilityDescription: "Column") ?? NSImage()
            ], trackingMode: .selectOne, target: self, action: #selector(toggled(_:)))
            seg.selectedSegment = 0
            item.view = seg
            viewSegmentedControl = seg
            return item

        default: return nil
        }
    }

    @objc private func toggled(_ seg: NSSegmentedControl) {
        onViewModeToggle?(seg.selectedSegment == 0 ? .list : .column)
    }

    @objc private func backClicked() {
        onBack?()
    }
}
