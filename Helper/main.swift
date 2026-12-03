import Foundation

// roothelper: small tool that the app launches with root privileges (persona override).
// Usage: roothelper <operation> [arguments]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let args = Array(CommandLine.arguments.dropFirst())

func arg(_ i: Int) -> String {
    if i < args.count { return args[i] }
    fail("missing argument")
}

guard let op = args.first else { fail("usage: roothelper <operation> [arguments]") }
let fm = FileManager.default

do {
    switch op {
    case "id":
        print("uid=\(getuid()) gid=\(getgid())")
    case "rm":
        try fm.removeItem(atPath: arg(1))
    case "mv":
        try fm.moveItem(atPath: arg(1), toPath: arg(2))
    case "cp":
        try fm.copyItem(atPath: arg(1), toPath: arg(2))
    case "mkdir":
        try fm.createDirectory(atPath: arg(1), withIntermediateDirectories: false)
    case "touch":
        if !fm.createFile(atPath: arg(1), contents: Data()) { fail("cannot create file") }
    case "chmod":
        guard let m = UInt16(arg(1), radix: 8) else { fail("bad mode") }
        try fm.setAttributes([.posixPermissions: NSNumber(value: m)], ofItemAtPath: arg(2))
    case "chown":
        guard let u = UInt32(arg(1)), let g = UInt32(arg(2)) else { fail("bad uid/gid") }
        if chown(arg(3), u, g) != 0 { fail(String(cString: strerror(errno))) }
    case "copyout":
        let dst = arg(2)
        try? fm.removeItem(atPath: dst)
        try fm.copyItem(atPath: arg(1), toPath: dst)
        _ = chmod(dst, 0o644)
    case "ls":
        let dir = arg(1)
        let names = try fm.contentsOfDirectory(atPath: dir)
        for n in names {
            let p = (dir as NSString).appendingPathComponent(n)
            var st = stat()
            if lstat(p, &st) != 0 { continue }
            let fmt = UInt32(st.st_mode) & 0o170000
            var isDir = fmt == 0o040000
            let isLink = fmt == 0o120000
            if isLink {
                var t = stat()
                if stat(p, &t) == 0 { isDir = (UInt32(t.st_mode) & 0o170000) == 0o040000 }
            }
            print("\(n)\t\(UInt32(st.st_mode))\t\(Int64(st.st_size))\t\(Double(st.st_mtimespec.tv_sec))\t\(isDir ? 1 : 0)\t\(isLink ? 1 : 0)")
        }
    default:
        fail("unknown operation: \(op)")
    }
} catch {
    fail(error.localizedDescription)
}
