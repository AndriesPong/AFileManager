import AppKit

class FileListViewController: NSViewController,
    NSTableViewDelegate, NSTableViewDataSource, NSFilePromiseProviderDelegate {

    var device: MTPDevice?
    var storage: MTPStorage?
    var onPathChanged: (([String]) -> Void)?

    // Navigation stack: each entry is (parentId, displayName)
    private var navStack: [(parentId: UInt32, name: String)] = []
    private var currentParentId: UInt32 = LIBMTP_FILES_AND_FOLDERS_ROOT
    private var items: [AndroidFile] = []
    private var tableView: NSTableView!

    private let nameColID = NSUserInterfaceItemIdentifier("Name")
    private let sizeColID = NSUserInterfaceItemIdentifier("Size")
    private let dateColID = NSUserInterfaceItemIdentifier("Date")

    override func loadView() { view = NSView() }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupTableView()
    }

    private func setupTableView() {
        tableView = NSTableView()
        tableView.style = .inset
        tableView.rowHeight = 22
        tableView.allowsMultipleSelection = true
        tableView.focusRingType = .none
        tableView.target = self
        tableView.doubleAction = #selector(doubleClicked)
        tableView.menu = makeContextMenu()

        for (id, title, width) in [
            (nameColID, "Name", CGFloat(320)),
            (sizeColID, "Size", CGFloat(80)),
            (dateColID, "Date Modified", CGFloat(150)),
        ] {
            let col = NSTableColumn(identifier: id)
            col.title = title; col.width = width
            tableView.addTableColumn(col)
        }

        tableView.delegate = self
        tableView.dataSource = self
        tableView.setDraggingSourceOperationMask(.copy, forLocal: false)
        tableView.registerForDraggedTypes([.fileURL, DragDropHelper.mtpFilePasteboardType])

        let scroll = NSScrollView()
        scroll.documentView = tableView
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    func loadRoot() {
        navStack = []
        currentParentId = LIBMTP_FILES_AND_FOLDERS_ROOT
        onPathChanged?([])
        loadCurrentFolder()
    }

    private func loadCurrentFolder() {
        guard let device = device, let storage = storage else { return }
        items = []
        tableView.reloadData()
        MTPFileOperation.shared.listFiles(device: device, storage: storage, parentId: currentParentId) { [weak self] files in
            self?.items = files
            self?.tableView.reloadData()
        }
    }

    // Navigate into a directory
    private func navigateInto(_ folder: AndroidFile) {
        navStack.append((parentId: currentParentId, name: folder.name))
        currentParentId = folder.objectId
        onPathChanged?(navStack.map { $0.name })
        loadCurrentFolder()
    }

    // Navigate back one level
    func navigateBack() {
        guard let parent = navStack.popLast() else { return }
        currentParentId = parent.parentId
        onPathChanged?(navStack.map { $0.name })
        loadCurrentFolder()
    }

    var canNavigateBack: Bool { !navStack.isEmpty }
    var currentPathSegments: [String] { navStack.map { $0.name } }

    // MARK: - Create Folder

    func createFolder() {
        guard let device = device, let storage = storage else { return }
        guard let window = view.window else { return }

        let alert = NSAlert()
        alert.messageText = "New Folder"
        alert.informativeText = "Enter a name for the new folder:"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 22))
        input.placeholderString = "Folder name"
        alert.accessoryView = input
        alert.window.initialFirstResponder = input

        alert.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .alertFirstButtonReturn else { return }
            let name = input.stringValue.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return }
            guard let self = self else { return }
            MTPFileOperation.shared.createFolder(device: device, storage: storage,
                                                  name: name, parentId: self.currentParentId) { result in
                if case .failure(let e) = result { self.showError(e.localizedDescription) }
                self.loadCurrentFolder()
            }
        }
    }

    // MARK: - Delete

    func deleteSelected() {
        guard let device = device else { return }
        let selected = tableView.selectedRowIndexes.compactMap { row -> AndroidFile? in
            guard row < items.count else { return nil }
            return items[row]
        }
        guard !selected.isEmpty else { return }

        let alert = NSAlert()
        alert.messageText = "Delete \(selected.count) item\(selected.count == 1 ? "" : "s")?"
        alert.informativeText = "This will permanently delete the selected item(s). This cannot be undone."
        alert.alertStyle = .critical
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard let window = view.window else { return }
        alert.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .alertFirstButtonReturn else { return }
            for file in selected {
                MTPFileOperation.shared.deleteFile(device: device, file: file) { result in
                    if case .failure(let e) = result { self?.showError(e.localizedDescription) }
                    self?.loadCurrentFolder()
                }
            }
        }
    }

    private func showError(_ msg: String) {
        let a = NSAlert(); a.messageText = "Error"; a.informativeText = msg; a.alertStyle = .warning
        if let w = view.window { a.beginSheetModal(for: w, completionHandler: nil) }
    }

    @objc private func doubleClicked() {
        let row = tableView.clickedRow
        guard row >= 0, row < items.count else { return }
        let item = items[row]
        if item.isDirectory { navigateInto(item) }
    }

    // MARK: - Context Menu

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Create Folder", action: #selector(contextCreateFolder), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Delete", action: #selector(contextDelete), keyEquivalent: ""))
        menu.items.forEach { $0.target = self }
        return menu
    }

    @objc private func contextCreateFolder() { createFolder() }
    @objc private func contextDelete() { deleteSelected() }

    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    // MARK: - NSTableViewDelegate

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < items.count else { return nil }
        let file = items[row]
        let colID = tableColumn?.identifier ?? nameColID
        let cellID = NSUserInterfaceItemIdentifier("FileCell-\(colID.rawValue)")
        var cell = tableView.makeView(withIdentifier: cellID, owner: self) as? NSTableCellView
        if cell == nil {
            cell = NSTableCellView(); cell?.identifier = cellID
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
        switch colID {
        case nameColID: cell?.textField?.stringValue = file.name
        case sizeColID:
            cell?.textField?.stringValue = file.isDirectory ? "—" : FileFormatter.formatSize(file.size)
            cell?.textField?.alignment = .right
        case dateColID: cell?.textField?.stringValue = FileFormatter.formatDate(file.dateModified)
        default: break
        }
        return cell
    }

    // MARK: - Drag Source

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard row < items.count, let device = device, let storage = storage else { return nil }
        return DragDropHelper.makeFilePromiseProviders(files: [items[row]], device: device, storage: storage, delegate: self).first
    }

    // MARK: - Drag Destination

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        tableView.setDropRow(-1, dropOperation: .on)
        if info.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: nil) { return .copy }
        if info.draggingPasteboard.data(forType: DragDropHelper.mtpFilePasteboardType) != nil { return .copy }
        return []
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        guard let device = device, let storage = storage else { return false }
        let parentId = currentParentId

        // Files from Finder
        if let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            for url in urls {
                MTPFileOperation.shared.uploadFile(device: device, storage: storage, localURL: url, parentId: parentId, progress: { _ in }) { [weak self] result in
                    if case .failure(let e) = result { self?.showError(e.localizedDescription) }
                    self?.loadCurrentFolder()
                }
            }
            return true
        }

        // Files from another MTP device
        if let items = DragDropHelper.readFromPasteboard(info.draggingPasteboard) {
            for dragItem in items {
                guard let srcDevice = DeviceManager.shared.devices.first(where: { $0.identifier == dragItem.deviceIdentifier }),
                      let _ = srcDevice.storages.first(where: { $0.storageId == dragItem.storageId })
                else { continue }
                let srcFile = AndroidFile(objectId: dragItem.objectId, parentId: 0, storageId: dragItem.storageId, name: dragItem.name, isDirectory: dragItem.isDirectory)
                let tmpURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString).appendingPathComponent(dragItem.name)
                try? FileManager.default.createDirectory(at: tmpURL.deletingLastPathComponent(), withIntermediateDirectories: true)

                MTPFileOperation.shared.downloadFile(device: srcDevice, file: srcFile, toDirectory: tmpURL.deletingLastPathComponent(), progress: { _ in }) { result in
                    guard case .success(let localURL) = result else { return }
                    MTPFileOperation.shared.uploadFile(device: device, storage: storage, localURL: localURL, parentId: parentId, progress: { _ in }) { [weak self] r in
                        try? FileManager.default.removeItem(at: tmpURL.deletingLastPathComponent())
                        if case .failure(let e) = r { self?.showError(e.localizedDescription) }
                        self?.loadCurrentFolder()
                    }
                }
            }
            return true
        }
        return false
    }

    // MARK: - NSFilePromiseProviderDelegate

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        (filePromiseProvider as? AndroidFilePromiseProvider)?.androidFile?.name ?? "file"
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void) {
        guard let provider = filePromiseProvider as? AndroidFilePromiseProvider,
              let file = provider.androidFile, let device = provider.device else {
            completionHandler(NSError(domain: "AFileManager", code: -1)); return
        }
        MTPFileOperation.shared.downloadFile(device: device, file: file, toDirectory: url.deletingLastPathComponent(), progress: { _ in }) { result in
            switch result {
            case .success: completionHandler(nil)
            case .failure(let e): completionHandler(e)
            }
        }
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { OperationQueue() }

    // MARK: - Key Events
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 51 || event.keyCode == 117 { deleteSelected() }
        else { super.keyDown(with: event) }
    }
}
