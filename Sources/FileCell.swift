import UIKit

final class FileCell: UICollectionViewCell {
    static let id = "FileCell"

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let sep = UIView()
    private let check = UIImageView()
    private var grid = false
    private var selecting = false

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .none; return f
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        iconView.contentMode = .scaleAspectFit
        subLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        subLabel.textColor = .secondaryLabel
        sep.backgroundColor = .separator
        check.image = UIImage(systemName: "checkmark.circle.fill")
        check.tintColor = Theme.accent
        check.isHidden = true
        for v in [iconView, titleLabel, subLabel, sep, check] as [UIView] { contentView.addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override var isSelected: Bool { didSet { refreshState() } }
    override var isHighlighted: Bool { didSet { refreshState() } }

    private func refreshState() {
        check.isHidden = !(selecting && isSelected)
        if selecting && isSelected {
            contentView.backgroundColor = Theme.accent.withAlphaComponent(0.15)
        } else if isHighlighted {
            contentView.backgroundColor = .tertiarySystemFill
        } else {
            contentView.backgroundColor = .clear
        }
    }

    func configure(item: FileItem, grid: Bool, selecting: Bool) {
        self.grid = grid
        self.selecting = selecting
        let (symbol, color) = Theme.icon(for: item)
        iconView.image = UIImage(systemName: symbol)
        iconView.tintColor = color

        var name = item.name
        if item.isSymlink, let t = item.symlinkTarget { name += " → " + t }
        titleLabel.text = name
        titleLabel.numberOfLines = grid ? 2 : 1
        titleLabel.textAlignment = grid ? .center : .natural
        titleLabel.font = grid ? .systemFont(ofSize: 11) : .systemFont(ofSize: 15, weight: .medium)

        if grid {
            subLabel.text = nil
        } else {
            var detail = item.permissions
            if !item.isDirectory {
                detail += "  ·  " + ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file)
            }
            if let d = item.modified { detail += "  ·  " + FileCell.dateFormatter.string(from: d) }
            subLabel.text = detail
        }
        sep.isHidden = grid
        refreshState()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let h = contentView.bounds.height
        if grid {
            let s: CGFloat = 44
            iconView.frame = CGRect(x: (w - s) / 2, y: 6, width: s, height: s)
            titleLabel.frame = CGRect(x: 4, y: 54, width: w - 8, height: 34)
            subLabel.frame = .zero
            check.frame = CGRect(x: w - 24, y: 4, width: 20, height: 20)
        } else {
            iconView.frame = CGRect(x: 14, y: (h - 32) / 2, width: 32, height: 32)
            let tx: CGFloat = 60
            titleLabel.frame = CGRect(x: tx, y: 9, width: max(0, w - tx - 44), height: 20)
            subLabel.frame = CGRect(x: tx, y: 31, width: max(0, w - tx - 44), height: 16)
            check.frame = CGRect(x: w - 36, y: (h - 22) / 2, width: 22, height: 22)
            sep.frame = CGRect(x: tx, y: h - 0.5, width: max(0, w - tx), height: 0.5)
        }
    }
}
