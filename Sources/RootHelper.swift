import Foundation

/// Talks to the `roothelper` binary that is bundled inside the app.
enum RootHelper {
    static var path: String { Bundle.main.bundlePath + "/roothelper" }
    static var available: Bool { FileManager.default.isExecutableFile(atPath: path) }

    private static func error(_ text: String) -> NSError {
        NSError(domain: "RootHelper", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }

    @discardableResult
    static func run(_ args: [String]) throws -> String {
        guard available else { throw error("Root helper is not part of this build.") }
        let outPath = NSTemporaryDirectory() + "rh-" + UUID().uuidString
        var cargs: [UnsafeMutablePointer<CChar>?] = ([path] + args).map { strdup($0) }
        cargs.append(nil)
        defer { for p in cargs { free(p) } }

        let rc = spawn_root(path, cargs, outPath)
        let text = (try? String(contentsOfFile: outPath, encoding: .utf8)) ?? ""
        try? FileManager.default.removeItem(atPath: outPath)

        if rc < 0 { throw error("Could not start the root helper (error \(-rc)).") }
        if rc != 0 { throw error(text.isEmpty ? "Root helper failed (code \(rc))." : text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return text
    }

    static func list(_ dir: URL) throws -> [FileItem] {
        let text = try run(["ls", dir.path])
        var items: [FileItem] = []
        for line in text.split(separator: "\n") {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 6, let mode = UInt32(f[1]), let size = Int64(f[2]), let mt = Double(f[3]) else { continue }
            let url = dir.appendingPathComponent(f[0])
            items.append(FileItem(url: url, name: f[0], ext: url.pathExtension.lowercased(),
                                  isDirectory: f[4] == "1", isSymlink: f[5] == "1", size: size,
                                  modified: Date(timeIntervalSince1970: mt), mode: mode,
                                  permissions: FileItem.permString(mode)))
        }
        return items
    }

    /// Reads a file the normal user is not allowed to read.
    static func readData(_ url: URL) -> Data? {
        let tmp = NSTemporaryDirectory() + "rd-" + UUID().uuidString
        guard (try? run(["copyout", url.path, tmp])) != nil else { return nil }
        defer { try? FileManager.default.removeItem(atPath: tmp) }
        return try? Data(contentsOf: URL(fileURLWithPath: tmp))
    }
}

/// File operations that first try normally and fall back to the root helper on permission errors.
extension FileOps {
    static func isPermissionError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && (ns.code == 257 || ns.code == 513 || ns.code == 642) { return true }
        if ns.domain == NSPOSIXErrorDomain && [1, 13, 30].contains(ns.code) { return true }
        if let under = ns.userInfo[NSUnderlyingErrorKey] as? NSError,
           under.domain == NSPOSIXErrorDomain && [1, 13, 30].contains(under.code) { return true }
        return false
    }

    private static func viaRoot(_ error: Error, _ args: [String]) throws {
        if isPermissionError(error) && RootHelper.available {
            try RootHelper.run(args)
        } else {
            throw error
        }
    }

    static func remove(_ url: URL) throws {
        do { try FileManager.default.removeItem(at: url) } catch { try viaRoot(error, ["rm", url.path]) }
    }

    static func move(_ src: URL, to dst: URL) throws {
        do { try FileManager.default.moveItem(at: src, to: dst) } catch { try viaRoot(error, ["mv", src.path, dst.path]) }
    }

    static func copy(_ src: URL, to dst: URL) throws {
        do { try FileManager.default.copyItem(at: src, to: dst) } catch { try viaRoot(error, ["cp", src.path, dst.path]) }
    }

    static func makeDirectory(_ url: URL) throws {
        do { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false) }
        catch { try viaRoot(error, ["mkdir", url.path]) }
    }

    static func createEmptyFile(_ url: URL) throws {
        if FileManager.default.createFile(atPath: url.path, contents: Data()) { return }
        try viaRoot(CocoaError(.fileWriteNoPermission), ["touch", url.path])
    }

    static func setPermissions(_ path: String, mode: UInt16) throws {
        do {
            try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: mode)], ofItemAtPath: path)
        } catch {
            try viaRoot(error, ["chmod", String(mode, radix: 8), path])
        }
    }
}
