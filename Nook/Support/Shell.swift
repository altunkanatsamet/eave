import AppKit

enum Shell {
    /// Kullanıcının araçlarını (node, bun, cargo, nvm…) bulabilmek için PATH hazırlığı.
    static let envPrelude = """
    export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:$HOME/.bun/bin:$HOME/.cargo/bin:$HOME/.volta/bin:$HOME/.local/bin:$HOME/go/bin:$PATH"; \
    [ -s "$HOME/.nvm/nvm.sh" ] && . "$HOME/.nvm/nvm.sh" >/dev/null 2>&1; \
    command -v fnm >/dev/null 2>&1 && eval "$(fnm env)" >/dev/null 2>&1; 
    """

    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Komutu senkron çalıştırır, stdout döner. Ana thread'de uzun işler için kullanma.
    @discardableResult
    static func run(_ command: String, login: Bool = false) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = [login ? "-lc" : "-c", command]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    static func runAsync(_ command: String, login: Bool = false, completion: ((String) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            let out = run(command, login: login)
            DispatchQueue.main.async { completion?(out) }
        }
    }

    private static let scriptQueue = DispatchQueue(label: "nook.applescript", qos: .userInitiated)

    /// AppleScript'i arka planda `osascript` ile çalıştırır; ana thread'i hiç bekletmez.
    static func appleScriptAsync(_ source: String, completion: ((String?) -> Void)? = nil) {
        scriptQueue.async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            var result: String?
            if (try? p.run()) != nil {
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                if p.terminationStatus == 0 {
                    result = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            if let completion { DispatchQueue.main.async { completion(result) } }
        }
    }

    /// Süreç içi AppleScript. Ana thread'de çağır, görünüm güncellemesi sırasında çağırma.
    @discardableResult
    static func appleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.stringValue
    }
}

enum Folders {
    static var pictures: URL { make("Pictures/Eave") }
    static var movies: URL { make("Movies/Eave") }

    private static func make(_ relative: String) -> URL {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(relative, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd 'saat' HH.mm.ss"
        return f.string(from: Date())
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

extension Int {
    /// 125 -> "02:05"
    var mmss: String { String(format: "%02d:%02d", self / 60, self % 60) }
}
