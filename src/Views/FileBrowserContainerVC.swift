import AppKit

class FileBrowserContainerVC: NSViewController {

    private var currentMode: ViewMode = .list
    private(set) var listVC   = FileListViewController()
    private var columnVC = FileColumnViewController()
    private var currentDevice: MTPDevice?
    private var currentStorage: MTPStorage?

    // Injected by MainWindowController so we can update toolbar items
    var toolbarDelegate: ToolbarDelegate?

    override func loadView() { view = NSView() }

    override func viewDidLoad() {
        super.viewDidLoad()
        showEmptyState()
    }

    private func showEmptyState() {
        children.forEach { $0.removeFromParent() }
        view.subviews.forEach { $0.removeFromSuperview() }
        let label = NSTextField(labelWithString: "No storage selected")
        label.textColor = .tertiaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    func load(device: MTPDevice, storage: MTPStorage) {
        currentDevice  = device
        currentStorage = storage
        listVC.device   = device; listVC.storage   = storage
        columnVC.device = device; columnVC.storage = storage
        listVC.onPathChanged = { [weak self] segments in
            guard let self = self else { return }
            self.toolbarDelegate?.setPath(segments, canGoBack: !segments.isEmpty && self.currentMode == .list)
        }
        switchViewMode(currentMode, reload: true)
    }

    func switchViewMode(_ mode: ViewMode, reload: Bool = false) {
        let previousMode = currentMode
        currentMode = mode
        // Back only valid in list mode
        toolbarDelegate?.setPath(
            listVC.canNavigateBack ? listVC.currentPathSegments : [],
            canGoBack: listVC.canNavigateBack && mode == .list
        )
        children.forEach { $0.removeFromParent() }
        view.subviews.forEach { $0.removeFromSuperview() }

        let vc: NSViewController = mode == .list ? listVC : columnVC
        addChild(vc)
        vc.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(vc.view)
        NSLayoutConstraint.activate([
            vc.view.topAnchor.constraint(equalTo: view.topAnchor),
            vc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            vc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            vc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        guard currentDevice != nil else { return }
        // Reload if explicitly requested, or if we're switching to a different mode
        // (the newly shown VC needs fresh data when first activated).
        if reload || mode != previousMode {
            if mode == .list { listVC.loadRoot() }
            else             { columnVC.loadRoot() }
        }
    }
}
