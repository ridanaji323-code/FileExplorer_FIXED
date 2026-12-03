import UIKit

final class TextViewerViewController: UIViewController {
    private let url: URL
    private let textView = UITextView()
    private var isPlist: Bool { url.pathExtension.lowercased() == "plist" }

    init(url: URL) {
        self.url = url
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(true, animated: false)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = url.lastPathComponent
        view.backgroundColor = .systemBackground
        textView.frame = view.bounds
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.autocapitalizationType = .none
        textView.autocorrectionType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.keyboardDismissMode = .interactive
        view.addSubview(textView)
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .save, target: self, action: #selector(save))
        load()
    }

    private func load() {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size > 5_000_000 {
            textView.text = "File too large to edit (\(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)))."
            textView.isEditable = false
            navigationItem.rightBarButtonItem = nil
            return
        }
        guard var data = (try? Data(contentsOf: url)) ?? RootHelper.readData(url) else {
            textView.text = "Cannot read file."
            textView.isEditable = false
            navigationItem.rightBarButtonItem = nil
            return
        }
        if isPlist,
           let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let xml = try? PropertyListSerialization.data(fromPropertyList: obj, format: .xml, options: 0) {
            data = xml
        }
        textView.text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    @objc private func save() {
        view.endEditing(true)
        do {
            try textView.text.data(using: .utf8)?.write(to: url, options: .atomic)
            let a = UIAlertController(title: "Saved", message: nil, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default))
            present(a, animated: true)
        } catch {
            let a = UIAlertController(title: "Error", message: error.localizedDescription, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default))
            present(a, animated: true)
        }
    }
}
