import UIKit

struct AppEntry {
    let name: String
    let bundleID: String
    let bundleURL: URL?
    let dataURL: URL?

    static func loadAll() -> [AppEntry] {
        let fm = FileManager.default
        var bundles: [String: (String, URL)] = [:]
        let bRoot = URL(fileURLWithPath: "/var/containers/Bundle/Application")
        for uuid in (try? fm.contentsOfDirectory(atPath: bRoot.path)) ?? [] {
            let c = bRoot.appendingPathComponent(uuid)
            guard let inner = try? fm.contentsOfDirectory(atPath: c.path),
                  let appName = inner.first(where: { $0.hasSuffix(".app") }) else { continue }
            let infoURL = c.appendingPathComponent(appName).appendingPathComponent("Info.plist")
            guard let info = NSDictionary(contentsOf: infoURL),
                  let id = info["CFBundleIdentifier"] as? String else { continue }
            let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? appName
            bundles[id] = (name, c)
        }
        let sysRoot = URL(fileURLWithPath: "/Applications")
        for appName in (try? fm.contentsOfDirectory(atPath: sysRoot.path)) ?? [] where appName.hasSuffix(".app") {
            let appURL = sysRoot.appendingPathComponent(appName)
            guard let info = NSDictionary(contentsOf: appURL.appendingPathComponent("Info.plist")),
                  let id = info["CFBundleIdentifier"] as? String, bundles[id] == nil else { continue }
            let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? appName
            bundles[id] = (name, appURL)
        }
        var data: [String: URL] = [:]
        let dRoot = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application")
        for uuid in (try? fm.contentsOfDirectory(atPath: dRoot.path)) ?? [] {
            let c = dRoot.appendingPathComponent(uuid)
            let meta = NSDictionary(contentsOf: c.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist"))
            if let id = meta?["MCMMetadataIdentifier"] as? String { data[id] = c }
        }
        let ids = Set(bundles.keys).union(data.keys)
        return ids.map { AppEntry(name: bundles[$0]?.0 ?? $0, bundleID: $0, bundleURL: bundles[$0]?.1, dataURL: data[$0]) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

final class AppsViewController: UITableViewController, UISearchResultsUpdating {
    private var all: [AppEntry] = []
    private var shown: [AppEntry] = []

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(true, animated: false)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Applications"
        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        navigationItem.searchController = search
        refreshControl = UIRefreshControl()
        refreshControl?.addTarget(self, action: #selector(reload), for: .valueChanged)
        reload()
    }

    @objc private func reload() {
        DispatchQueue.global().async {
            let list = AppEntry.loadAll()
            DispatchQueue.main.async {
                self.all = list
                self.shown = list
                self.tableView.reloadData()
                self.refreshControl?.endRefreshing()
            }
        }
    }

    func updateSearchResults(for searchController: UISearchController) {
        let q = (searchController.searchBar.text ?? "").lowercased()
        shown = q.isEmpty ? all : all.filter { $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q) }
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shown.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "app") ??
            UITableViewCell(style: .subtitle, reuseIdentifier: "app")
        let e = shown[indexPath.row]
        cell.textLabel?.text = e.name
        cell.detailTextLabel?.text = e.bundleID
        cell.imageView?.image = UIImage(systemName: "app.fill")
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let e = shown[indexPath.row]
        let sheet = UIAlertController(title: e.name, message: e.bundleID, preferredStyle: .actionSheet)
        if let b = e.bundleURL {
            sheet.addAction(UIAlertAction(title: "Bundle (.app)", style: .default) { _ in self.push(b) })
        }
        if let d = e.dataURL {
            sheet.addAction(UIAlertAction(title: "Data", style: .default) { _ in self.push(d) })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let cell = tableView.cellForRow(at: indexPath) {
            sheet.popoverPresentationController?.sourceView = cell
            sheet.popoverPresentationController?.sourceRect = cell.bounds
        }
        present(sheet, animated: true)
    }

    private func push(_ url: URL) {
        navigationController?.pushViewController(FileBrowserViewController(directory: url), animated: true)
    }
}
