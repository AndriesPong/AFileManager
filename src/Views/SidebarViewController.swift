import AppKit

class SidebarViewController: NSViewController, NSOutlineViewDelegate, NSOutlineViewDataSource {

    var onStorageSelected: ((MTPDevice, MTPStorage) -> Void)?

    private var outlineView: NSOutlineView!
    private var devices: [MTPDevice] { DeviceManager.shared.devices }

    override func loadView() { view = NSView(); view.wantsLayer = true }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        NotificationCenter.default.addObserver(self, selector: #selector(reload),
                                               name: .deviceListDidChange, object: nil)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        outlineView.reloadData()
    }

    private func setupUI() {
        let header = NSTextField(labelWithString: "DEVICES")
        header.font = .systemFont(ofSize: 11, weight: .semibold)
        header.textColor = .secondaryLabelColor
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)

        outlineView = NSOutlineView()
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Col"))
        outlineView.addTableColumn(col)
        outlineView.outlineTableColumn = col
        outlineView.headerView = nil
        outlineView.delegate = self
        outlineView.dataSource = self
        outlineView.selectionHighlightStyle = .sourceList
        outlineView.rowHeight = 28
        outlineView.indentationPerLevel = 14
        outlineView.focusRingType = .none

        let scroll = NSScrollView()
        scroll.documentView = outlineView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 4),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    @objc private func reload() {
        DispatchQueue.main.async {
            self.outlineView.reloadData()
            // Auto-expand all devices
            for device in self.devices {
                self.outlineView.expandItem(device)
            }
        }
    }

    // MARK: - NSOutlineViewDataSource

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if item == nil { return devices.count }
        if let device = item as? MTPDevice { return device.storages.count }
        return 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if item == nil { return devices[index] }
        return (item as! MTPDevice).storages[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        return item is MTPDevice
    }

    // MARK: - NSOutlineViewDelegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("Cell")
        var cell = outlineView.makeView(withIdentifier: id, owner: self) as? NSTableCellView
        if cell == nil {
            cell = NSTableCellView()
            cell?.identifier = id
            let tf = NSTextField(labelWithString: "")
            tf.translatesAutoresizingMaskIntoConstraints = false
            tf.lineBreakMode = .byTruncatingTail
            cell?.addSubview(tf); cell?.textField = tf
            NSLayoutConstraint.activate([
                tf.leadingAnchor.constraint(equalTo: cell!.leadingAnchor, constant: 2),
                tf.trailingAnchor.constraint(equalTo: cell!.trailingAnchor, constant: -2),
                tf.centerYAnchor.constraint(equalTo: cell!.centerYAnchor),
            ])
        }
        if let device = item as? MTPDevice {
            cell?.textField?.stringValue = device.displayName
            cell?.textField?.font = .systemFont(ofSize: 13, weight: .semibold)
        } else if let storage = item as? MTPStorage {
            cell?.textField?.stringValue = storage.displayName
            cell?.textField?.font = .systemFont(ofSize: 12)
        }
        return cell
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        let row = outlineView.selectedRow
        guard row >= 0, let storage = outlineView.item(atRow: row) as? MTPStorage else { return }
        // Find parent device
        guard let device = outlineView.parent(forItem: storage) as? MTPDevice else { return }
        onStorageSelected?(device, storage)
    }
}
