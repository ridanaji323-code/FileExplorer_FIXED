import UIKit

final class SearchResultsViewController: UITableViewController {
    private let results: [URL]

    init(results: [URL], query: String) {
        self.results = results
        super.init(style: .plain)
        title = "“\(query)” – \(results.count)"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(true, animated: false)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { results.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "r") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "r")
        let url = results[indexPath.row]
        cell.textLabel?.text = url.lastPathComponent
        cell.detailTextLabel?.text = url.deletingLastPathComponent().path
        cell.detailTextLabel?.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        cell.imageView?.image = UIImage(systemName: isDir.boolValue ? "folder.fill" : "doc")
        return cell
    }

    /// Opens the folder that contains the result (or the folder itself).
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let url = results[indexPath.row]
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        let target = isDir.boolValue ? url : url.deletingLastPathComponent()
        navigationController?.pushViewController(FileBrowserViewController(directory: target), animated: true)
    }
}
