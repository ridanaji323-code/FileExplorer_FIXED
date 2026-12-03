import UIKit
import SQLite3

final class SQLiteViewerViewController: UITableViewController {
    private let url: URL
    private var db: OpaquePointer?
    private var tables: [String] = []

    init(url: URL) {
        self.url = url
        super.init(style: .insetGrouped)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    deinit {
        if let d = db { sqlite3_close(d) }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(true, animated: false)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = url.lastPathComponent
        if let message = openDatabase() {
            let label = UILabel()
            label.text = message
            label.numberOfLines = 0
            label.textAlignment = .center
            label.textColor = .secondaryLabel
            tableView.backgroundView = label
        }
    }

    /// Returns an error message, or nil on success.
    private func openDatabase() -> String? {
        if sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK && loadTables() { return nil }
        if let d = db { sqlite3_close(d); db = nil }
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString + ".db")
        do { try FileManager.default.copyItem(at: url, to: tmp) } catch { return error.localizedDescription }
        if sqlite3_open_v2(tmp.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK && loadTables() { return nil }
        return "Not a valid SQLite database."
    }

    private func loadTables() -> Bool {
        tables = []
        guard let handle = db else { return false }
        var stmt: OpaquePointer?
        let sql = "SELECT name FROM sqlite_master WHERE type IN ('table','view') ORDER BY name"
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(stmt) }
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let c = sqlite3_column_text(stmt, 0) { tables.append(String(cString: c)) }
        }
        return true
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { tables.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "t") ?? UITableViewCell(style: .default, reuseIdentifier: "t")
        cell.textLabel?.text = tables[indexPath.row]
        cell.imageView?.image = UIImage(systemName: "tablecells")
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        navigationController?.pushViewController(
            TableDumpViewController(db: db, table: tables[indexPath.row]), animated: true)
    }
}

final class TableDumpViewController: UIViewController {
    private let db: OpaquePointer?
    private let table: String
    private let textView = UITextView()

    init(db: OpaquePointer?, table: String) {
        self.db = db
        self.table = table
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(true, animated: false)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = table
        view.backgroundColor = .systemBackground
        textView.frame = view.bounds
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textView.isEditable = false
        textView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        view.addSubview(textView)
        textView.text = dump()
    }

    private func dump() -> String {
        guard let handle = db else { return "Database is not open." }
        let quoted = "\"" + table.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, "SELECT * FROM \(quoted) LIMIT 500", -1, &stmt, nil) == SQLITE_OK else {
            return "Query failed."
        }
        defer { sqlite3_finalize(stmt) }
        let cols = Int(sqlite3_column_count(stmt))
        var names: [String] = []
        for i in 0..<cols {
            if let n = sqlite3_column_name(stmt, Int32(i)) { names.append(String(cString: n)) } else { names.append("?") }
        }
        var out = names.joined(separator: " | ") + "\n" + String(repeating: "-", count: 40) + "\n"
        var rows = 0
        while sqlite3_step(stmt) == SQLITE_ROW {
            var cells: [String] = []
            for i in 0..<cols {
                let idx = Int32(i)
                let type = sqlite3_column_type(stmt, idx)
                if type == SQLITE_NULL {
                    cells.append("NULL")
                } else if type == SQLITE_BLOB {
                    cells.append("<blob \(sqlite3_column_bytes(stmt, idx)) bytes>")
                } else if let c = sqlite3_column_text(stmt, idx) {
                    cells.append(String(cString: c))
                } else {
                    cells.append("")
                }
            }
            out += cells.joined(separator: " | ") + "\n"
            rows += 1
        }
        out += "\n\(rows) rows (first 500 shown)"
        return out
    }
}
