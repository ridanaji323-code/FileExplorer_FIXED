import UIKit
import QuickLook
import AVKit
import ZIPFoundation

final class FileBrowserViewController: UIViewController,
    UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout,
    UISearchResultsUpdating, QLPreviewControllerDataSource {

    private let dir: URL
    private var allItems: [FileItem] = []
    private var displayed: [FileItem] = []
    private var searchText = ""
    private var isSelecting = false
    private var previewURL: URL?
    private var lastWidth: CGFloat = 0
    private var normalToolbar: [UIBarButtonItem] = []
    private var selectionToolbar: [UIBarButtonItem] = []

    private var collectionView: UICollectionView!
    private let crumbScroll = UIScrollView()
    private let crumbStack = UIStackView()
    private let refresh = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let emptyLabel = UILabel()

    private static let textExts: Set<String> = [
        "txt", "md", "json", "plist", "xml", "log", "swift", "h", "m", "mm", "c", "cpp", "py", "js",
        "html", "css", "sh", "strings", "yaml", "yml", "conf", "ini", "csv", "list", "entitlements"
    ]
    private static let imageExts: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "bmp", "tiff", "webp"]
    private static let mediaExts: Set<String> = ["mp4", "m4v", "mov", "mp3", "m4a", "wav", "aac", "caf", "aiff"]
    private static let dbExts: Set<String> = ["sqlite", "sqlite3", "db", "sqlitedb"]

    init(directory: URL) {
        self.dir = directory
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = dir.path == "/" ? "/" : dir.lastPathComponent

        setupBreadcrumb()

        let layout = UICollectionViewFlowLayout()
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .systemBackground
        collectionView.alwaysBounceVertical = true
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(FileCell.self, forCellWithReuseIdentifier: FileCell.id)
        collectionView.refreshControl = refresh
        refresh.addTarget(self, action: #selector(pulled), for: .valueChanged)
        view.addSubview(collectionView)

        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        view.addSubview(emptyLabel)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true
        view.addSubview(spinner)

        NSLayoutConstraint.activate([
            crumbScroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            crumbScroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            crumbScroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            crumbScroll.heightAnchor.constraint(equalToConstant: 38),
            collectionView.topAnchor.constraint(equalTo: crumbScroll.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            emptyLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = true

        func flex() -> UIBarButtonItem { UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil) }
        let del = UIBarButtonItem(title: "Delete", style: .plain, target: self, action: #selector(selDelete))
        del.tintColor = .systemRed
        selectionToolbar = [
            UIBarButtonItem(title: "Copy", style: .plain, target: self, action: #selector(selCopy)), flex(),
            UIBarButtonItem(title: "Cut", style: .plain, target: self, action: #selector(selCut)), flex(),
            UIBarButtonItem(title: "Zip", style: .plain, target: self, action: #selector(selZip)), flex(),
            UIBarButtonItem(title: "Share", style: .plain, target: self, action: #selector(selShare)), flex(),
            del
        ]
        normalToolbar = [
            UIBarButtonItem(image: UIImage(systemName: "house"), style: .plain, target: self, action: #selector(openHome)), flex(),
            UIBarButtonItem(image: UIImage(systemName: "square.grid.2x2"), style: .plain, target: self, action: #selector(openApps)), flex(),
            UIBarButtonItem(image: UIImage(systemName: "star"), style: .plain, target: self, action: #selector(openBookmarks)), flex(),
            UIBarButtonItem(image: UIImage(systemName: "doc.on.clipboard"), style: .plain, target: self, action: #selector(pasteTapped)), flex(),
            UIBarButtonItem(image: UIImage(systemName: "plus.circle"), menu: newMenu())
        ]
        toolbarItems = normalToolbar
        updateNav()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(false, animated: false)
        loadItems()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if abs(view.bounds.width - lastWidth) > 0.5 {
            lastWidth = view.bounds.width
            collectionView.collectionViewLayout.invalidateLayout()
        }
        crumbScroll.layoutIfNeeded()
        let maxX = crumbScroll.contentSize.width - crumbScroll.bounds.width
        if maxX > 0 { crumbScroll.contentOffset = CGPoint(x: maxX, y: 0) }
    }

    // MARK: Breadcrumb

    private func setupBreadcrumb() {
        crumbScroll.translatesAutoresizingMaskIntoConstraints = false
        crumbScroll.showsHorizontalScrollIndicator = false
        crumbScroll.backgroundColor = .secondarySystemBackground
        view.addSubview(crumbScroll)

        crumbStack.translatesAutoresizingMaskIntoConstraints = false
        crumbStack.axis = .horizontal
        crumbStack.alignment = .center
        crumbStack.spacing = 2
        crumbScroll.addSubview(crumbStack)
        NSLayoutConstraint.activate([
            crumbStack.leadingAnchor.constraint(equalTo: crumbScroll.contentLayoutGuide.leadingAnchor, constant: 10),
            crumbStack.trailingAnchor.constraint(equalTo: crumbScroll.contentLayoutGuide.trailingAnchor, constant: -10),
            crumbStack.topAnchor.constraint(equalTo: crumbScroll.contentLayoutGuide.topAnchor),
            crumbStack.bottomAnchor.constraint(equalTo: crumbScroll.contentLayoutGuide.bottomAnchor),
            crumbStack.heightAnchor.constraint(equalTo: crumbScroll.frameLayoutGuide.heightAnchor)
        ])

        var current = URL(fileURLWithPath: "/")
        addCrumb(title: "/", url: current)
        for comp in dir.pathComponents where comp != "/" {
            current = current.appendingPathComponent(comp)
            let sep = UILabel()
            sep.text = "›"
            sep.textColor = .tertiaryLabel
            crumbStack.addArrangedSubview(sep)
            addCrumb(title: comp, url: current)
        }
    }

    private func addCrumb(title: String, url: URL) {
        let action = UIAction(title: title) { [weak self] _ in self?.go(to: url) }
        let b = UIButton(type: .system, primaryAction: action)
        b.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        crumbStack.addArrangedSubview(b)
    }

    private func go(to url: URL) {
        if url.path == dir.path { return }
        navigationController?.pushViewController(FileBrowserViewController(directory: url), animated: true)
    }

    // MARK: Data

    @objc private func pulled() { loadItems() }

    private func loadItems() {
        do {
            allItems = try FileItem.load(directory: dir)
            emptyLabel.text = nil
        } catch {
            if FileOps.isPermissionError(error), RootHelper.available, let rootItems = try? RootHelper.list(dir) {
                allItems = rootItems
                emptyLabel.text = nil
            } else {
                allItems = []
                emptyLabel.text = error.localizedDescription
            }
        }
        refresh.endRefreshing()
        refreshView()
    }

    private func refreshView() {
        var list = allItems
        if !Prefs.showHidden { list = list.filter { !$0.name.hasPrefix(".") } }
        if !searchText.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(searchText) } }
        let asc = Prefs.ascending
        let key = Prefs.sortKey
        list.sort { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            var r: ComparisonResult
            switch key {
            case .name:
                r = a.name.localizedCaseInsensitiveCompare(b.name)
            case .size:
                r = a.size == b.size ? .orderedSame : (a.size < b.size ? .orderedAscending : .orderedDescending)
            case .date:
                r = (a.modified ?? Date.distantPast).compare(b.modified ?? Date.distantPast)
            case .kind:
                r = a.ext.localizedCaseInsensitiveCompare(b.ext)
                if r == .orderedSame { r = a.name.localizedCaseInsensitiveCompare(b.name) }
            }
            return asc ? (r == .orderedAscending) : (r == .orderedDescending)
        }
        displayed = list
        navigationItem.prompt = "\(list.count) items"
        emptyLabel.isHidden = !(list.isEmpty && !(emptyLabel.text ?? "").isEmpty)
        collectionView.reloadData()
        updateNav()
    }

    func updateSearchResults(for searchController: UISearchController) {
        searchText = searchController.searchBar.text ?? ""
        refreshView()
    }

    // MARK: Collection view

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { displayed.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: FileCell.id, for: indexPath) as! FileCell
        cell.configure(item: displayed[indexPath.item], grid: Prefs.grid, selecting: isSelecting)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let w = collectionView.bounds.width
        if Prefs.grid {
            let inset: CGFloat = 12
            let cols = max(3, Int((w - inset) / 96))
            let cw = floor((w - inset * CGFloat(cols + 1)) / CGFloat(cols))
            return CGSize(width: cw, height: 96)
        }
        return CGSize(width: w, height: 58)
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        insetForSectionAt section: Int) -> UIEdgeInsets {
        Prefs.grid ? UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12) : .zero
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        minimumLineSpacingForSectionAt section: Int) -> CGFloat { Prefs.grid ? 8 : 0 }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        minimumInteritemSpacingForSectionAt section: Int) -> CGFloat { Prefs.grid ? 12 : 0 }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if isSelecting { updateSelectionTitle(); return }
        collectionView.deselectItem(at: indexPath, animated: true)
        open(displayed[indexPath.item])
    }

    func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath) {
        if isSelecting { updateSelectionTitle() }
    }

    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath,
                        point: CGPoint) -> UIContextMenuConfiguration? {
        if isSelecting { return nil }
        let item = displayed[indexPath.item]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            self?.menu(for: item)
        }
    }

    private func menu(for item: FileItem) -> UIMenu {
        var groups: [UIMenuElement] = []

        if !item.isDirectory {
            groups.append(UIMenu(title: "", options: .displayInline, children: [
                UIAction(title: "Open as Text", image: UIImage(systemName: "doc.text")) { [weak self] _ in
                    self?.navigationController?.pushViewController(TextViewerViewController(url: item.url), animated: true) },
                UIAction(title: "Open as Hex", image: UIImage(systemName: "number")) { [weak self] _ in
                    self?.navigationController?.pushViewController(HexViewerViewController(url: item.url), animated: true) },
                UIAction(title: "Open as SQLite", image: UIImage(systemName: "cylinder.split.1x2")) { [weak self] _ in
                    self?.navigationController?.pushViewController(SQLiteViewerViewController(url: item.url), animated: true) }
            ]))
        }

        groups.append(UIMenu(title: "", options: .displayInline, children: [
            UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in self?.copy([item]) },
            UIAction(title: "Cut", image: UIImage(systemName: "scissors")) { [weak self] _ in self?.cut([item]) },
            UIAction(title: "Duplicate", image: UIImage(systemName: "plus.square.on.square")) { [weak self] _ in self?.duplicate(item) },
            UIAction(title: "Rename", image: UIImage(systemName: "pencil")) { [weak self] _ in self?.rename(item) }
        ]))

        var archiveActions: [UIMenuElement] = [
            UIAction(title: "Compress", image: UIImage(systemName: "archivebox")) { [weak self] _ in self?.compress([item]) }
        ]
        if item.ext == "zip" {
            archiveActions.append(UIAction(title: "Extract here", image: UIImage(systemName: "tray.and.arrow.down")) { [weak self] _ in
                self?.extract(item) })
        }
        groups.append(UIMenu(title: "", options: .displayInline, children: archiveActions))

        var misc: [UIMenuElement] = [
            UIAction(title: "Permissions & Info", image: UIImage(systemName: "info.circle")) { [weak self] _ in self?.showInfo(item) },
            UIAction(title: "Share", image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in self?.share([item]) }
        ]
        if item.isDirectory {
            misc.append(UIAction(title: "Add to Bookmarks", image: UIImage(systemName: "star")) { _ in
                Bookmarks.add(item.url.path) })
        }
        groups.append(UIMenu(title: "", options: .displayInline, children: misc))

        groups.append(UIAction(title: "Delete", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            self?.confirmDelete([item]) })

        return UIMenu(title: item.name, children: groups)
    }

    // MARK: Navigation bar

    private func updateNav() {
        let menuItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"), menu: makeMenu())
        let selectItem = UIBarButtonItem(title: isSelecting ? "Done" : "Select", style: .plain,
                                         target: self, action: #selector(toggleSelect))
        navigationItem.rightBarButtonItems = [menuItem, selectItem]
    }

    private func sortAction(_ title: String, _ key: SortKey) -> UIAction {
        UIAction(title: title, state: Prefs.sortKey == key ? .on : .off) { [weak self] _ in
            Prefs.sortKey = key
            self?.refreshView()
        }
    }

    private func makeMenu() -> UIMenu {
        let ascending = Prefs.ascending
        let sortMenu = UIMenu(title: "Sort by", image: UIImage(systemName: "arrow.up.arrow.down"), children: [
            sortAction("Name", .name), sortAction("Size", .size), sortAction("Date", .date), sortAction("Kind", .kind),
            UIAction(title: ascending ? "Ascending" : "Descending",
                     image: UIImage(systemName: ascending ? "arrow.up" : "arrow.down")) { [weak self] _ in
                Prefs.ascending = !Prefs.ascending
                self?.refreshView()
            }
        ])
        let viewMode = UIAction(title: Prefs.grid ? "List view" : "Grid view",
                                image: UIImage(systemName: Prefs.grid ? "list.bullet" : "square.grid.2x2")) { [weak self] _ in
            Prefs.grid = !Prefs.grid
            self?.collectionView.collectionViewLayout.invalidateLayout()
            self?.refreshView()
        }
        let hidden = UIAction(title: "Show hidden files", image: UIImage(systemName: "eye"),
                              state: Prefs.showHidden ? .on : .off) { [weak self] _ in
            Prefs.showHidden = !Prefs.showHidden
            self?.refreshView()
        }
        let create = UIMenu(title: "", options: .displayInline, children: [
            UIAction(title: "New folder", image: UIImage(systemName: "folder.badge.plus")) { [weak self] _ in self?.newFolder() },
            UIAction(title: "New file", image: UIImage(systemName: "doc.badge.plus")) { [weak self] _ in self?.newFile() },
            UIAction(title: "Paste (\(Clipboard.urls.count))", image: UIImage(systemName: "doc.on.clipboard"),
                     attributes: Clipboard.urls.isEmpty ? .disabled : []) { [weak self] _ in self?.paste() }
        ])
        let nav = UIMenu(title: "", options: .displayInline, children: [
            UIAction(title: "Go to path", image: UIImage(systemName: "arrow.right.circle")) { [weak self] _ in self?.goToPath() },
            UIAction(title: "Search subfolders", image: UIImage(systemName: "magnifyingglass")) { [weak self] _ in self?.searchSubfolders() },
            UIAction(title: "Check root access", image: UIImage(systemName: "key")) { [weak self] _ in self?.checkRoot() },
            UIAction(title: "Bookmark this folder", image: UIImage(systemName: "star")) { [weak self] _ in
                if let p = self?.dir.path { Bookmarks.add(p) } }
        ])
        return UIMenu(title: "", children: [sortMenu, viewMode, hidden, create, nav])
    }

    // MARK: Selection mode

    @objc private func toggleSelect() {
        isSelecting = !isSelecting
        collectionView.allowsMultipleSelection = isSelecting
        if !isSelecting {
            for ip in collectionView.indexPathsForSelectedItems ?? [] {
                collectionView.deselectItem(at: ip, animated: false)
            }
            navigationItem.title = dir.path == "/" ? "/" : dir.lastPathComponent
        } else {
            updateSelectionTitle()
        }
        setToolbarItems(isSelecting ? selectionToolbar : normalToolbar, animated: true)
        updateNav()
        collectionView.reloadData()
    }

    private func selectedItems() -> [FileItem] {
        (collectionView.indexPathsForSelectedItems ?? []).sorted().map { displayed[$0.item] }
    }

    private func updateSelectionTitle() {
        navigationItem.title = "\(collectionView.indexPathsForSelectedItems?.count ?? 0) selected"
    }

    @objc private func selCopy() { copy(selectedItems()); toggleSelect() }
    @objc private func selCut() { cut(selectedItems()); toggleSelect() }
    @objc private func selZip() { compress(selectedItems()); toggleSelect() }
    @objc private func selShare() { share(selectedItems()) }
    @objc private func selDelete() {
        let items = selectedItems()
        if !items.isEmpty { confirmDelete(items) }
    }

    // MARK: Open

    private func open(_ item: FileItem) {
        if item.isDirectory {
            navigationController?.pushViewController(FileBrowserViewController(directory: item.url), animated: true)
            return
        }
        let ext = item.ext
        if Self.imageExts.contains(ext) {
            navigationController?.pushViewController(ImageViewerViewController(url: item.url), animated: true)
        } else if Self.mediaExts.contains(ext) {
            let player = AVPlayerViewController()
            player.player = AVPlayer(url: item.url)
            present(player, animated: true) { player.player?.play() }
        } else if Self.dbExts.contains(ext) {
            navigationController?.pushViewController(SQLiteViewerViewController(url: item.url), animated: true)
        } else if Self.textExts.contains(ext) || item.size == 0 {
            navigationController?.pushViewController(TextViewerViewController(url: item.url), animated: true)
        } else {
            previewURL = item.url
            let ql = QLPreviewController()
            ql.dataSource = self
            present(ql, animated: true)
        }
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { previewURL == nil ? 0 : 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        (previewURL ?? dir) as NSURL
    }

    // MARK: File operations

    private func copy(_ items: [FileItem]) {
        Clipboard.urls = items.map { $0.url }
        Clipboard.isCut = false
        updateNav()
    }

    private func cut(_ items: [FileItem]) {
        Clipboard.urls = items.map { $0.url }
        Clipboard.isCut = true
        updateNav()
    }

    private func paste() {
        let urls = Clipboard.urls
        guard !urls.isEmpty else { return }

        let conflicts = urls.filter {
            $0.standardizedFileURL != self.dir.appendingPathComponent($0.lastPathComponent).standardizedFileURL &&
            FileManager.default.fileExists(atPath: self.dir.appendingPathComponent($0.lastPathComponent).path)
        }

        let performPaste: (Bool) -> Void = { [weak self] keepBoth in
            guard let self = self else { return }
            let moving = Clipboard.isCut
            self.background {
                for src in urls {
                    let samePath = src.standardizedFileURL ==
                        self.dir.appendingPathComponent(src.lastPathComponent).standardizedFileURL
                    if samePath { continue }

                    let normalDest = self.dir.appendingPathComponent(src.lastPathComponent)
                    let dest = keepBoth ? FileOps.uniqueURL(in: self.dir, name: src.lastPathComponent) : normalDest
                    let exists = FileManager.default.fileExists(atPath: dest.path)

                    if exists && !keepBoth {
                        try FileOps.copyReplacing(src, to: dest)
                        if moving { try FileOps.remove(src) }
                    } else if moving {
                        try FileOps.move(src, to: dest)
                    } else {
                        try FileOps.copy(src, to: dest)
                    }
                }
                if moving { DispatchQueue.main.async { Clipboard.urls = []; self.updateNav() } }
            }
        }

        if conflicts.isEmpty {
            performPaste(false)
            return
        }

        let names = conflicts.prefix(3).map { $0.lastPathComponent }.joined(separator: "\\n")
        let extra = conflicts.count > 3 ? "\\n…and \\(conflicts.count - 3) more" : ""
        let alert = UIAlertController(
            title: "Replace existing items?",
            message: "An item with the same name already exists:\\n\\(names)\\(extra)",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Keep Both", style: .default) { _ in performPaste(true) })
        alert.addAction(UIAlertAction(title: "Replace", style: .destructive) { _ in performPaste(false) })
        present(alert, animated: true)
    }

    private func duplicate(_ item: FileItem) {
        background {
            let dest = FileOps.uniqueURL(in: self.dir, name: item.name)
            try FileOps.copy(item.url, to: dest)
        }
    }

    private func compress(_ items: [FileItem]) {
        background {
            for item in items {
                let dest = FileOps.uniqueURL(in: self.dir, name: item.name + ".zip")
                try FileManager.default.zipItem(at: item.url, to: dest, compressionMethod: .deflate)
            }
        }
    }

    private func extract(_ item: FileItem) {
        background {
            let base = (item.name as NSString).deletingPathExtension
            let dest = FileOps.uniqueURL(in: self.dir, name: base)
            try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: false)
            try FileManager.default.unzipItem(at: item.url, to: dest)
        }
    }

    private func rename(_ item: FileItem) {
        prompt(title: "Rename", text: item.name) { name in
            try FileOps.move(item.url, to: self.dir.appendingPathComponent(name))
        }
    }

    private func newFolder() {
        prompt(title: "New folder", text: "") { name in
            try FileOps.makeDirectory(self.dir.appendingPathComponent(name))
        }
    }

    private func newFile() {
        prompt(title: "New file", text: "") { name in
            try FileOps.createEmptyFile(self.dir.appendingPathComponent(name))
        }
    }

    private func confirmDelete(_ items: [FileItem]) {
        let title = items.count == 1 ? "Delete \(items[0].name)?" : "Delete \(items.count) items?"
        let a = UIAlertController(title: title, message: "This cannot be undone.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.background {
                for item in items { try FileOps.remove(item.url) }
            }
            if self?.isSelecting == true { self?.toggleSelect() }
        })
        present(a, animated: true)
    }

    private func share(_ items: [FileItem]) {
        if items.isEmpty { return }
        let vc = UIActivityViewController(activityItems: items.map { $0.url }, applicationActivities: nil)
        vc.popoverPresentationController?.sourceView = view
        vc.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(vc, animated: true)
    }

    private func goToPath() {
        let a = UIAlertController(title: "Go to path", message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = "/"; $0.autocapitalizationType = .none; $0.autocorrectionType = .no }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Go", style: .default) { [weak self] _ in
            let path = a.textFields?.first?.text ?? "/"
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                self?.go(to: URL(fileURLWithPath: path))
            } else {
                self?.show(CocoaError(.fileNoSuchFile))
            }
        })
        present(a, animated: true)
    }

    private func showInfo(_ item: FileItem) {
        var text = "Path: \(item.url.path)\nPermissions: \(item.permissions)"
        if !item.isDirectory { text += "\nSize: \(ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file))" }
        if let d = item.modified { text += "\nModified: \(DateFormatter.localizedString(from: d, dateStyle: .medium, timeStyle: .short))" }
        if let t = item.symlinkTarget { text += "\nSymlink → \(t)" }
        let a = UIAlertController(title: item.name, message: text, preferredStyle: .alert)
        a.addTextField { tf in
            tf.text = String(item.mode & 0o7777, radix: 8)
            tf.placeholder = "chmod (octal, e.g. 755)"
            tf.keyboardType = .numberPad
        }
        a.addAction(UIAlertAction(title: "Close", style: .cancel))
        a.addAction(UIAlertAction(title: "Apply chmod", style: .default) { [weak self] _ in
            guard let t = a.textFields?.first?.text, let m = UInt16(t, radix: 8) else { return }
            do {
                try FileOps.setPermissions(item.url.path, mode: m)
                self?.loadItems()
            } catch {
                self?.show(error)
            }
        })
        present(a, animated: true)
    }

    // MARK: Toolbar actions

    private func checkRoot() {
        DispatchQueue.global(qos: .userInitiated).async {
            var message: String
            do { message = try RootHelper.run(["id"]) } catch { message = error.localizedDescription }
            DispatchQueue.main.async {
                let a = UIAlertController(title: "Root helper", message: message, preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "OK", style: .default))
                self.present(a, animated: true)
            }
        }
    }

    @objc private func openHome() {
        go(to: URL(fileURLWithPath: "/var/mobile"))
    }

    @objc private func openApps() {
        navigationController?.pushViewController(AppsViewController(), animated: true)
    }

    @objc private func openBookmarks() {
        navigationController?.pushViewController(BookmarksViewController(), animated: true)
    }

    @objc private func pasteTapped() {
        if !Clipboard.urls.isEmpty { paste() }
    }

    private func newMenu() -> UIMenu {
        UIMenu(title: "", children: [
            UIAction(title: "New folder", image: UIImage(systemName: "folder.badge.plus")) { [weak self] _ in self?.newFolder() },
            UIAction(title: "New file", image: UIImage(systemName: "doc.badge.plus")) { [weak self] _ in self?.newFile() }
        ])
    }

    private func searchSubfolders() {
        let a = UIAlertController(title: "Search subfolders", message: "Looks in this folder and everything under it.",
                                  preferredStyle: .alert)
        a.addTextField { $0.placeholder = "name contains…"; $0.autocapitalizationType = .none; $0.autocorrectionType = .no }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Search", style: .default) { [weak self] _ in
            guard let self = self, let q = a.textFields?.first?.text, !q.isEmpty else { return }
            self.spinner.startAnimating()
            let root = self.dir
            DispatchQueue.global(qos: .userInitiated).async {
                var found: [URL] = []
                if let en = FileManager.default.enumerator(atPath: root.path) {
                    for case let rel as String in en {
                        if (rel as NSString).lastPathComponent.localizedCaseInsensitiveContains(q) {
                            found.append(root.appendingPathComponent(rel))
                            if found.count >= 500 { break }
                        }
                    }
                }
                DispatchQueue.main.async {
                    self.spinner.stopAnimating()
                    self.navigationController?.pushViewController(
                        SearchResultsViewController(results: found, query: q), animated: true)
                }
            }
        })
        present(a, animated: true)
    }

    // MARK: Helpers

    private func prompt(title: String, text: String, action: @escaping (String) throws -> Void) {
        let a = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = text; $0.autocapitalizationType = .none; $0.autocorrectionType = .no }
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            guard let name = a.textFields?.first?.text, !name.isEmpty, !name.contains("/") else { return }
            do { try action(name); self?.loadItems() } catch { self?.show(error) }
        })
        present(a, animated: true)
    }

    /// Runs file work off the main thread, then reloads and reports any error.
    private func background(_ work: @escaping () throws -> Void) {
        spinner.startAnimating()
        DispatchQueue.global(qos: .userInitiated).async {
            var failure: Error?
            do { try work() } catch { failure = error }
            DispatchQueue.main.async {
                self.spinner.stopAnimating()
                if let e = failure { self.show(e) }
                self.loadItems()
            }
        }
    }

    private func show(_ error: Error) {
        let a = UIAlertController(title: "Error", message: error.localizedDescription, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default))
        present(a, animated: true)
    }
}
