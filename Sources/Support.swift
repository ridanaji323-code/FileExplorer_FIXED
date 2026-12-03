import UIKit

enum SortKey: Int { case name, size, date, kind }

enum Prefs {
    private static let d = UserDefaults.standard
    static var sortKey: SortKey {
        get { SortKey(rawValue: d.integer(forKey: "sortKey")) ?? .name }
        set { d.set(newValue.rawValue, forKey: "sortKey") }
    }
    static var ascending: Bool {
        get { !d.bool(forKey: "descending") }
        set { d.set(!newValue, forKey: "descending") }
    }
    static var showHidden: Bool {
        get { (d.object(forKey: "showHidden") as? Bool) ?? true }
        set { d.set(newValue, forKey: "showHidden") }
    }
    static var grid: Bool {
        get { d.bool(forKey: "grid") }
        set { d.set(newValue, forKey: "grid") }
    }
}

enum Clipboard {
    static var urls: [URL] = []
    static var isCut = false
}

enum Bookmarks {
    private static let key = "bookmarks"
    static let defaults = [
        "/", "/var/mobile", "/var/mobile/Media", "/var/mobile/Media/DCIM", "/Applications",
        "/var/containers/Bundle/Application", "/var/mobile/Containers/Data/Application",
        "/System/Library", "/private/var"
    ]
    static var all: [String] {
        get { UserDefaults.standard.stringArray(forKey: key) ?? defaults }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    static func add(_ path: String) {
        var a = all
        if !a.contains(path) { a.append(path); all = a }
    }
}

enum FileOps {
    /// Replaces an existing destination safely by staging the new item beside it first.
    /// Supports both files and directories.
    static func copyReplacing(_ src: URL, to dst: URL) throws {
        if src.standardizedFileURL == dst.standardizedFileURL { return }
        let fm = FileManager.default
        let staging = dst.deletingLastPathComponent()
            .appendingPathComponent(".replace-" + UUID().uuidString)
        try copy(src, to: staging)
        do {
            if fm.fileExists(atPath: dst.path) { try remove(dst) }
            try move(staging, to: dst)
        } catch {
            try? remove(staging)
            throw error
        }
    }

    /// Returns a destination URL in `dir` that does not exist yet ("name copy", "name copy 2", ...).
    static func uniqueURL(in dir: URL, name: String) -> URL {
        let fm = FileManager.default
        var dest = dir.appendingPathComponent(name)
        if !fm.fileExists(atPath: dest.path) { return dest }
        let ns = name as NSString
        let ext = ns.pathExtension
        let base = ns.deletingPathExtension
        var n = 1
        repeat {
            let suffix = n == 1 ? " copy" : " copy \(n)"
            dest = dir.appendingPathComponent(base + suffix + (ext.isEmpty ? "" : "." + ext))
            n += 1
        } while fm.fileExists(atPath: dest.path)
        return dest
    }
}

enum Theme {
    static let accent = UIColor.systemBlue

    private static let images: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "bmp", "tiff", "webp"]
    private static let video: Set<String> = ["mp4", "m4v", "mov", "avi", "mkv"]
    private static let audio: Set<String> = ["mp3", "m4a", "wav", "aac", "caf", "aiff", "flac"]
    private static let archives: Set<String> = ["zip", "gz", "tgz", "tar", "7z", "rar", "bz2", "xz"]
    private static let packages: Set<String> = ["ipa", "deb", "app", "dmg"]
    private static let configs: Set<String> = ["plist", "json", "xml", "yml", "yaml", "strings", "conf", "ini", "entitlements"]
    private static let code: Set<String> = ["swift", "h", "m", "mm", "c", "cpp", "py", "js", "sh", "rb", "java", "php", "css", "html"]
    private static let databases: Set<String> = ["sqlite", "sqlite3", "db", "sqlitedb"]
    private static let text: Set<String> = ["txt", "md", "log", "csv", "list"]

    static func icon(for item: FileItem) -> (String, UIColor) {
        if item.isDirectory {
            return ("folder.fill", item.isSymlink ? UIColor.systemIndigo : UIColor.systemBlue)
        }
        let e = item.ext
        if images.contains(e) { return ("photo.fill", .systemPink) }
        if video.contains(e) { return ("film.fill", .systemPurple) }
        if audio.contains(e) { return ("music.note", .systemRed) }
        if archives.contains(e) { return ("archivebox.fill", .systemBrown) }
        if packages.contains(e) { return ("shippingbox.fill", .systemOrange) }
        if configs.contains(e) { return ("doc.text.fill", .systemOrange) }
        if code.contains(e) { return ("chevron.left.forwardslash.chevron.right", .systemGreen) }
        if databases.contains(e) { return ("cylinder.split.1x2.fill", .systemIndigo) }
        if e == "pdf" { return ("doc.richtext.fill", .systemRed) }
        if text.contains(e) { return ("doc.text.fill", .systemGray) }
        if e == "dylib" || (e.isEmpty && (item.mode & 0o111) != 0) { return ("gearshape.2.fill", .systemGreen) }
        return ("doc.fill", .secondaryLabel)
    }
}
