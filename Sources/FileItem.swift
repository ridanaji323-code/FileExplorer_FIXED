import Foundation

struct FileItem {
    let url: URL
    let name: String
    let ext: String
    let isDirectory: Bool
    let isSymlink: Bool
    let size: Int64
    let modified: Date?
    let mode: UInt32
    let permissions: String

    static func load(directory: URL) throws -> [FileItem] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        return names.map { make(directory.appendingPathComponent($0)) }
    }

    static func make(_ url: URL) -> FileItem {
        var st = stat()
        let ok = lstat(url.path, &st) == 0
        let m = ok ? UInt32(st.st_mode) : 0
        let link = ok && (m & 0o170000) == 0o120000
        var isDir = ok && (m & 0o170000) == 0o040000
        if link {
            var t = stat()
            if stat(url.path, &t) == 0 { isDir = (UInt32(t.st_mode) & 0o170000) == 0o040000 }
        }
        let size: Int64 = ok ? Int64(st.st_size) : 0
        let mtime: Date? = ok ? Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec)) : nil
        return FileItem(url: url, name: url.lastPathComponent, ext: url.pathExtension.lowercased(),
                        isDirectory: isDir, isSymlink: link, size: size, modified: mtime,
                        mode: m, permissions: ok ? permString(m) : "?")
    }

    static func permString(_ m: UInt32) -> String {
        var s: String
        switch m & 0o170000 {
        case 0o040000: s = "d"
        case 0o120000: s = "l"
        default: s = "-"
        }
        let flags = Array("rwxrwxrwx")
        for i in 0..<9 {
            let bit = UInt32(1) << UInt32(8 - i)
            s.append((m & bit) != 0 ? flags[i] : "-")
        }
        return s
    }

    var symlinkTarget: String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)
    }
}
