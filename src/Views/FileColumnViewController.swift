import AppKit

// Sentinel item representing a folder whose children are still loading.
private class LoadingItem: NSObject {}
private let loadingsentinel = LoadingItem()

class FileColumnViewController: NSViewController, NSBrowserDelegate {

    var device: MTPDevice?
    var storage: MTPStorage?

    private var browser: NSBrowser!

    // Cache: objectId -> children (nil = not yet loaded)
    private var childCache: [UInt32: [AndroidFile]] = [:]
    // Track in-flight fetches so we don't double-fetch
    private var fetching: Set<UInt32> = []

    override func loadView() { view = NSView() }

    override func viewDidLoad() {
        super.viewDidLoad()
        browser = NSBrowser()
        browser.delegate = self
        browser.maxVisibleColumns = 4
        browser.minColumnWidth = 200
        browser.hasHorizontalScroller = true
        browser.separatesColumns = true
        browser.allowsMultipleSelection = true
        browser.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(browser)
        NSLayoutConstraint.activate([
            browser.topAnchor.constraint(equalTo: view.topAnchor),
            browser.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            browser.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            browser.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    func loadRoot() {
        childCache.removeAll()
        fetching.removeAll()
        browser.loadColumnZero()
        fetchChildren(parentId: LIBMTP_FILES_AND_FOLDERS_ROOT)
    }

    // MARK: - Fetching

    private func fetchChildren(parentId: UInt32) {
        guard let device = device, let storage = storage else { return }
        guard !fetching.contains(parentId) else { return }
        fetching.insert(parentId)
        MTPFileOperation.shared.listFiles(device: device, storage: storage, parentId: parentId) { [weak self] files in
            guard let self = self else { return }
            self.fetching.remove(parentId)
            self.childCache[parentId] = files
            // Tell the browser to reload the column showing this parent's children.
            // We scan columns to find which one corresponds to this parentId.
            self.browser.loadColumnZero()
        }
    }

    // MARK: - Context Menu

    func createFolder() {
        guard let device = device, let storage = storage else { return }
        guard let window = view.window else { return }

        // Determine parent: the selected item's objectId, or root
        let parentId: UInt32
        if let sel = browser.selectedCell() as? NSBrowserCell,
           let file = itemForCell(sel, inColumn: browser.selectedColumn) {
            parentId = file.isDirectory ? file.objectId : file.parentId
        } else {
            parentId = LIBMTP_FILES_AND_FOLDERS_ROOT
        }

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
            guard !name.isEmpty, let self = self else { return }
            MTPFileOperation.shared.createFolder(device: device, storage: storage,
                                                  name: name, parentId: parentId) { result in
                if case .failure(let e) = result { self.showError(e.localizedDescription) }
                self.invalidateCache(for: parentId)
            }
        }
    }

    func deleteSelected() {
        guard let device = device else { return }
        let col = browser.selectedColumn
        guard col >= 0 else { return }
        let rows = browser.selectedRowIndexes(inColumn: col) ?? IndexSet()
        let selected: [AndroidFile] = rows.compactMap { row in
            guard let cell = browser.loadedCell(atRow: row, column: col) as? NSBrowserCell else { return nil }
            return itemForCell(cell, inColumn: col)
        }
        guard !selected.isEmpty, let window = view.window else { return }

        let alert = NSAlert()
        alert.messageText = "Delete \(selected.count) item\(selected.count == 1 ? "" : "s")?"
        alert.informativeText = "This will permanently delete the selected item(s). This cannot be undone."
        alert.alertStyle = .critical
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .alertFirstButtonReturn else { return }
            for file in selected {
                MTPFileOperation.shared.deleteFile(device: device, file: file) { result in
                    if case .failure(let e) = result { self?.showError(e.localizedDescription) }
                    self?.invalidateCache(for: file.parentId)
                }
            }
        }
    }

    private func invalidateCache(for parentId: UInt32) {
        childCache.removeValue(forKey: parentId)
        fetchChildren(parentId: parentId)
    }

    private func showError(_ msg: String) {
        let a = NSAlert(); a.messageText = "Error"; a.informativeText = msg; a.alertStyle = .warning
        if let w = view.window { a.beginSheetModal(for: w, completionHandler: nil) }
    }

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

    // MARK: - Item-based NSBrowserDelegate

    func browser(_ browser: NSBrowser, numberOfChildrenOfItem item: Any?) -> Int {
        let parentId = objectId(of: item)
        if let children = childCache[parentId] {
            return children.count
        }
        // Not cached yet — kick off a fetch and return 1 for the loading placeholder
        fetchChildren(parentId: parentId)
        return 1
    }

    func browser(_ browser: NSBrowser, child index: Int, ofItem item: Any?) -> Any {
        let parentId = objectId(of: item)
        if let children = childCache[parentId], index < children.count {
            return children[index]
        }
        return loadingsentinel
    }

    func browser(_ browser: NSBrowser, isLeafItem item: Any?) -> Bool {
        guard let file = item as? AndroidFile else { return true }
        return !file.isDirectory
    }

    func browser(_ browser: NSBrowser, objectValueForItem item: Any?) -> Any? {
        if item is LoadingItem { return "Loading…" }
        guard let file = item as? AndroidFile else { return nil }
        return file.name
    }

    func browser(_ browser: NSBrowser, shouldEditItem item: Any?) -> Bool { false }

    func rootItem(for browser: NSBrowser) -> Any? { nil }

    // MARK: - Helpers

    private func objectId(of item: Any?) -> UInt32 {
        guard let file = item as? AndroidFile else { return LIBMTP_FILES_AND_FOLDERS_ROOT }
        return file.objectId
    }

    private func itemForCell(_ cell: NSBrowserCell, inColumn col: Int) -> AndroidFile? {
        let row = browser.selectedRowIndexes(inColumn: col)?.first ?? -1
        guard row >= 0 else { return nil }
        guard let item = browser.item(atRow: row, inColumn: col) as? AndroidFile else { return nil }
        return item
    }
}
