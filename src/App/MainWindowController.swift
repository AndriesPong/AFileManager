import AppKit

class MainWindowController: NSWindowController {

    private var splitViewController: NSSplitViewController!
    private var sidebarViewController: SidebarViewController!
    private var fileBrowserContainer: FileBrowserContainerVC!
    private var toolbarDelegate: ToolbarDelegate!

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "AFileManager"
        window.center()
        window.isRestorable = false
        window.minSize = NSSize(width: 640, height: 440)
        self.init(window: window)
        setupSplitView()
        setupToolbar()
    }

    private func setupSplitView() {
        splitViewController = NSSplitViewController()
        splitViewController.splitView.isVertical = true

        sidebarViewController = SidebarViewController()
        fileBrowserContainer = FileBrowserContainerVC()

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarViewController)
        sidebarItem.minimumThickness = 190
        sidebarItem.maximumThickness = 300

        let contentItem = NSSplitViewItem(viewController: fileBrowserContainer)
        contentItem.minimumThickness = 420

        splitViewController.addSplitViewItem(sidebarItem)
        splitViewController.addSplitViewItem(contentItem)
        window?.contentViewController = splitViewController

        sidebarViewController.onStorageSelected = { [weak self] device, storage in
            self?.fileBrowserContainer.load(device: device, storage: storage)
            self?.toolbarDelegate?.setDevice(device)
        }
    }

    private func setupToolbar() {
        toolbarDelegate = ToolbarDelegate()
        toolbarDelegate.onViewModeToggle = { [weak self] mode in
            self?.fileBrowserContainer.switchViewMode(mode)
        }
        toolbarDelegate.onBack = { [weak self] in
            self?.fileBrowserContainer.listVC.navigateBack()
        }
        fileBrowserContainer.toolbarDelegate = toolbarDelegate
        let toolbar = NSToolbar(identifier: "MainToolbar")
        toolbar.delegate = toolbarDelegate
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        window?.toolbar = toolbar
    }

    @objc func switchToListView() {
        fileBrowserContainer.switchViewMode(.list)
        toolbarDelegate.syncViewMode(.list)
    }
    @objc func switchToColumnView() {
        fileBrowserContainer.switchViewMode(.column)
        toolbarDelegate.syncViewMode(.column)
    }
}
