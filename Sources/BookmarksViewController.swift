import UIKit

final class BookmarksViewController: UITableViewController {
    private var paths: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Bookmarks"
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(true, animated: false)
        paths = Bookmarks.all
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { paths.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "bm") ??
            UITableViewCell(style: .default, reuseIdentifier: "bm")
        cell.textLabel?.text = paths[indexPath.row]
        cell.textLabel?.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        cell.imageView?.image = UIImage(systemName: "star.fill")
        cell.imageView?.tintColor = .systemYellow
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let url = URL(fileURLWithPath: paths[indexPath.row])
        navigationController?.pushViewController(FileBrowserViewController(directory: url), animated: true)
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle,
                            forRowAt indexPath: IndexPath) {
        if editingStyle == .delete {
            paths.remove(at: indexPath.row)
            Bookmarks.all = paths
            tableView.deleteRows(at: [indexPath], with: .automatic)
        }
    }
}
