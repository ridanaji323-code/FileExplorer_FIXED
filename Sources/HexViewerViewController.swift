import UIKit

final class HexViewerViewController: UIViewController {
    private let url: URL
    private let textView = UITextView()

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
        title = url.lastPathComponent + " (hex)"
        view.backgroundColor = .systemBackground
        textView.frame = view.bounds
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textView.isEditable = false
        textView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        view.addSubview(textView)
        textView.text = render()
    }

    private func hex(_ value: Int, width: Int) -> String {
        let s = String(value, radix: 16, uppercase: true)
        return String(repeating: "0", count: max(0, width - s.count)) + s
    }

    private func render() -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "Cannot read file." }
        let data = handle.readData(ofLength: 65536)
        handle.closeFile()
        let bytes = [UInt8](data)
        var out = ""
        var offset = 0
        while offset < bytes.count {
            let end = min(offset + 16, bytes.count)
            var hexPart = ""
            var asciiPart = ""
            for i in offset..<end {
                hexPart += hex(Int(bytes[i]), width: 2) + " "
                let b = bytes[i]
                asciiPart += (b >= 32 && b < 127) ? String(UnicodeScalar(b)) : "."
            }
            hexPart += String(repeating: "   ", count: 16 - (end - offset))
            out += hex(offset, width: 8) + "  " + hexPart + " " + asciiPart + "\n"
            offset += 16
        }
        if out.isEmpty { out = "(empty file)" }
        return out
    }
}
