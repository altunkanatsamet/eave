import AppKit
import SwiftUI

struct Project: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var path: String
    var command: String
}

struct RunState {
    enum Status: Equatable { case stopped, running, finished, crashed(Int32) }
    var status: Status = .stopped
    var logs: [String] = []
    var port: Int?
    var startedAt: Date?
    var isRunning: Bool { status == .running }
}

final class ProjectStore: ObservableObject {
    static let shared = ProjectStore()

    @Published var projects: [Project] = [] { didSet { save() } }
    @Published private(set) var states: [UUID: RunState] = [:]

    private var processes: [UUID: Process] = [:]
    private var userStopped: Set<UUID> = []
    private let key = "projects"
    private static let ansi = try! NSRegularExpression(pattern: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]")
    private static let portRegex = try! NSRegularExpression(
        pattern: "(?:localhost|127\\.0\\.0\\.1|0\\.0\\.0\\.0|\\[::1?\\]|\\[::\\]):(\\d{2,5})")

    var runningCount: Int { states.values.filter(\.isRunning).count }

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([Project].self, from: data) {
            projects = list
        }
        // Eski sürümün hepsine verdiği 8000 portunu projeye özel porta taşı
        for i in projects.indices where projects[i].command.hasPrefix("python3 -m http.server 8000")
            || projects[i].command.contains("&& python3 -m http.server 8000") {
            let port = CommandDetector.staticPort(for: projects[i].path)
            projects[i].command = projects[i].command.replacingOccurrences(of: "http.server 8000", with: "http.server \(port)")
        }
        // Komutu boş kalmış projeler için yeni algılayıcıyla tekrar dene
        let empty = projects.filter { $0.command.isEmpty }
        if !empty.isEmpty {
            DispatchQueue.global(qos: .utility).async {
                let found = empty.map { ($0.id, CommandDetector.best(at: URL(fileURLWithPath: $0.path))) }
                DispatchQueue.main.async {
                    for (id, cmd) in found where !cmd.isEmpty {
                        if let i = self.projects.firstIndex(where: { $0.id == id }), self.projects[i].command.isEmpty {
                            self.projects[i].command = cmd
                        }
                    }
                }
            }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(projects) { UserDefaults.standard.set(data, forKey: key) }
    }

    func state(_ p: Project) -> RunState { states[p.id] ?? RunState() }

    // MARK: Ekleme

    func addProjectViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Projeyi ekle"
        panel.message = "Eave'e eklemek istediğin proje klasörlerini seç"
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] resp in
            guard resp == .OK, let self else { return }
            for url in panel.urls { self.add(url: url) }
            NotchViewModel.shared.show(.projects)
        }
    }

    func add(url: URL) {
        guard !projects.contains(where: { $0.path == url.path }) else { return }
        projects.append(Project(name: url.lastPathComponent, path: url.path, command: Self.detectCommand(at: url)))
    }

    func remove(_ p: Project) {
        stop(p)
        projects.removeAll { $0.id == p.id }
        states[p.id] = nil
    }

    func updateCommand(_ p: Project, to command: String) {
        guard let i = projects.firstIndex(where: { $0.id == p.id }) else { return }
        projects[i].command = command
    }

    static func detectCommand(at url: URL) -> String { CommandDetector.best(at: url) }

    func add(urls: [URL]) { for u in urls { add(url: u) } }

    // MARK: Çalıştırma

    func toggle(_ p: Project) { state(p).isRunning ? stop(p) : run(p) }

    func run(_ p: Project) {
        guard processes[p.id] == nil else { return }
        guard !p.command.trimmingCharacters(in: .whitespaces).isEmpty else {
            NotchViewModel.shared.peek("\(p.name) için önce bir komut yaz", icon: "exclamationmark.triangle.fill", tint: .orange)
            return
        }
        var (command, note) = Self.prepare(p)
        if let port = Self.declaredPort(in: command), let owner = Self.listener(on: port) {
            let ownerName = projects.first { pr in processes[pr.id].map { Self.isAncestor($0.processIdentifier, of: owner.pid) } ?? false }?.name
            if command.contains("http.server") {
                let free = Self.freePort(after: port)
                command = command.replacingOccurrences(of: "http.server \(port)", with: "http.server \(free)")
                note = [note, "\(port) portu dolu (\(ownerName ?? owner.name)), bu sefer \(free) kullanılıyor"].compactMap { $0 }.joined(separator: "\n• ")
            } else {
                note = [note, "Dikkat: \(port) portunu zaten \(ownerName ?? owner.name) kullanıyor"].compactMap { $0 }.joined(separator: "\n• ")
                NotchViewModel.shared.peek("\(port) portu dolu · \(ownerName ?? owner.name)", icon: "exclamationmark.triangle.fill", tint: .orange)
            }
        }
        // Statik sunucu tarayıcıya "önbelleğe alma" desin; dosyayı değiştirince hemen görünsün
        command = Self.noCacheStaticServer(command)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        proc.arguments = ["-lc", Shell.envPrelude + "cd \(Shell.quote(p.path)) && \(command)"]
        proc.currentDirectoryURL = URL(fileURLWithPath: p.path)
        var env = ProcessInfo.processInfo.environment
        env["BROWSER"] = "none"          // create-react-app vb. tarayıcı açmasın
        env["FORCE_COLOR"] = "0"
        env["NO_COLOR"] = "1"
        env["PYTHONUNBUFFERED"] = "1"
        proc.environment = env

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        proc.standardInput = FileHandle.nullDevice
        let id = p.id
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty else { h.readabilityHandler = nil; return }
            let text = String(decoding: data, as: UTF8.self)
            DispatchQueue.main.async { self?.append(id, text) }
        }
        proc.terminationHandler = { [weak self] pr in
            let code = pr.terminationStatus
            DispatchQueue.main.async { self?.didExit(id, code: code) }
        }

        var st = RunState()
        st.status = .running
        st.startedAt = Date()
        st.logs = (note.map { $0.components(separatedBy: "\n").map { $0.hasPrefix("•") ? $0 : "• " + $0 } } ?? []) + ["$ \(p.command)"]
        states[id] = st
        do {
            try proc.run()
            processes[id] = proc
        } catch {
            states[id]?.status = .crashed(-1)
            states[id]?.logs.append("Başlatılamadı: \(error.localizedDescription)")
        }
    }

    /// Komutta açıkça yazılmış port (http.server 8000, --port 3000, -p 5000, localhost:8080).
    static func declaredPort(in cmd: String) -> Int? {
        let re = try! NSRegularExpression(pattern: #"(?:http\.server\s+|--port[ =]|\s-p\s+|localhost:)(\d{2,5})"#)
        guard let m = re.firstMatch(in: cmd, range: NSRange(cmd.startIndex..., in: cmd)),
              let r = Range(m.range(at: 1), in: cmd) else { return nil }
        return Int(cmd[r])
    }

    /// Portu dinleyen süreç (pid, ad).
    static func listener(on port: Int) -> (pid: pid_t, name: String)? {
        let out = Shell.run("/usr/sbin/lsof -nP -iTCP:\(port) -sTCP:LISTEN -Fpc")
        var pid: pid_t?
        var name = "başka bir uygulama"
        for line in out.split(separator: "\n") {
            if line.hasPrefix("p") { pid = pid ?? pid_t(line.dropFirst()) }
            if line.hasPrefix("c") { name = String(line.dropFirst()) }
        }
        return pid.map { ($0, name) }
    }

    static func freePort(after port: Int) -> Int {
        var p = port + 1
        while listener(on: p) != nil && p < port + 50 { p += 1 }
        return p
    }

    static func isAncestor(_ root: pid_t, of pid: pid_t) -> Bool {
        pid == root || descendants(of: root).contains(pid)
    }

    /// `python3 -m http.server …` yerine aynı işi yapan ama Cache-Control: no-store gönderen sürümü çalıştırır.
    static func noCacheStaticServer(_ cmd: String) -> String {
        let re = try! NSRegularExpression(pattern: #"(\S*python3?)\s+-m\s+http\.server(?:\s+(\d+))?(?:\s+--directory\s+('[^']*'|\S+))?\s*$"#)
        guard let m = re.firstMatch(in: cmd, range: NSRange(cmd.startIndex..., in: cmd)),
              let whole = Range(m.range, in: cmd), let pyR = Range(m.range(at: 1), in: cmd) else { return cmd }
        let py = String(cmd[pyR])
        let port = Range(m.range(at: 2), in: cmd).map { String(cmd[$0]) } ?? "8000"
        let dir = Range(m.range(at: 3), in: cmd).map { String(cmd[$0]) } ?? "."
        let script = "import functools,http.server as h,sys;"
            + "C=type('C',(h.SimpleHTTPRequestHandler,),{'end_headers':lambda s:(s.send_header('Cache-Control','no-store'),h.SimpleHTTPRequestHandler.end_headers(s))});"
            + "S=h.ThreadingHTTPServer(('',int(sys.argv[1])),functools.partial(C,directory=sys.argv[2]));"
            + "print('Serving HTTP on localhost:'+sys.argv[1],flush=True);S.serve_forever()"
        return cmd.replacingCharacters(in: whole, with: "\(py) -c \(Shell.quote(script)) \(port) \(dir)")
    }

    /// Komutu çalıştırmadan önce eksik kurulumları tamamlar (örn. node_modules yoksa önce paketleri kurar).
    static func prepare(_ p: Project) -> (String, String?) {
        var dir = URL(fileURLWithPath: p.path)
        var rest = p.command
        if let m = p.command.range(of: #"^cd\s+('[^']*'|\S+)\s*&&\s*"#, options: .regularExpression) {
            var sub = String(p.command[m]).dropFirst(3).trimmingCharacters(in: .whitespaces)
            sub = sub.replacingOccurrences(of: "&&", with: "").trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "'"))
            dir = dir.appendingPathComponent(sub)
            rest = String(p.command[m.upperBound...])
        }
        let fm = FileManager.default
        let usesNode = ["npm ", "yarn", "pnpm", "bun ", "npx "].contains { rest.hasPrefix($0) }
        if usesNode, fm.fileExists(atPath: dir.appendingPathComponent("package.json").path),
           !fm.fileExists(atPath: dir.appendingPathComponent("node_modules").path) {
            let installer = rest.hasPrefix("yarn") ? "yarn install" : rest.hasPrefix("pnpm") ? "pnpm install"
                : rest.hasPrefix("bun") ? "bun install" : "npm install"
            let cd = p.command.count > rest.count ? String(p.command.dropLast(rest.count)) : ""
            return ("\(cd)\(installer) && \(rest)", "Paketler kurulu değil, önce \(installer) çalışacak")
        }
        return (p.command, nil)
    }

    func stop(_ p: Project) {
        guard let proc = processes[p.id] else { return }
        userStopped.insert(p.id)
        let pid = proc.processIdentifier
        DispatchQueue.global(qos: .userInitiated).async {
            Self.killTree(pid, signal: SIGTERM)
            Thread.sleep(forTimeInterval: 3)
            if proc.isRunning { Self.killTree(pid, signal: SIGKILL) }
        }
    }

    func stopAllSync() {
        for (_, proc) in processes { Self.killTree(proc.processIdentifier, signal: SIGTERM) }
    }

    static func descendants(of pid: pid_t) -> [pid_t] {
        let out = Shell.run("/usr/bin/pgrep -P \(pid)")
        let kids = out.split(whereSeparator: \.isNewline).compactMap { pid_t($0.trimmingCharacters(in: .whitespaces)) }
        return kids + kids.flatMap { descendants(of: $0) }
    }

    private static func killTree(_ pid: pid_t, signal: Int32) {
        let all = descendants(of: pid)
        for k in all.reversed() { kill(k, signal) }
        kill(pid, signal)
    }

    private func append(_ id: UUID, _ chunk: String) {
        guard states[id] != nil else { return }
        let ns = chunk as NSString
        let clean = Self.ansi.stringByReplacingMatches(in: chunk, range: NSRange(location: 0, length: ns.length), withTemplate: "")
        let lines = clean.split(omittingEmptySubsequences: true, whereSeparator: { $0 == "\n" || $0 == "\r" }).map(String.init)
        states[id]?.logs.append(contentsOf: lines)
        if let count = states[id]?.logs.count, count > 500 { states[id]?.logs.removeFirst(count - 500) }

        if states[id]?.port == nil,
           let m = Self.portRegex.firstMatch(in: clean, range: NSRange(location: 0, length: (clean as NSString).length)),
           let r = Range(m.range(at: 1), in: clean), let port = Int(clean[r]) {
            states[id]?.port = port
            if let p = projects.first(where: { $0.id == id }) {
                NotchViewModel.shared.peek("\(p.name) hazır · :\(port)", icon: "bolt.fill", tint: .green) {
                    NSWorkspace.shared.open(URL(string: "http://localhost:\(port)")!)
                }
            }
        }
    }

    private func didExit(_ id: UUID, code: Int32) {
        processes[id] = nil
        let stoppedByUser = userStopped.remove(id) != nil
        guard states[id] != nil else { return }
        states[id]?.port = nil
        let name = projects.first(where: { $0.id == id })?.name ?? "Proje"
        if stoppedByUser {
            states[id]?.status = .stopped
            states[id]?.logs.append("— durduruldu —")
            NotchViewModel.shared.peek("\(name) durduruldu", icon: "stop.circle.fill", tint: .secondary)
        } else if code == 0 {
            states[id]?.status = .finished
            states[id]?.logs.append("— tamamlandı —")
            NotchViewModel.shared.peek("\(name) tamamlandı", icon: "checkmark.circle.fill", tint: .green)
        } else if code == 127 {
            states[id]?.status = .crashed(code)
            let tool = projects.first(where: { $0.id == id })?.command.split(separator: " ").first.map(String.init) ?? ""
            states[id]?.logs.append("— komut bulunamadı: bu bilgisayarda kurulu olmayan bir araç kullanılıyor (\(tool)) —")
            NotchViewModel.shared.peek("\(name): komut bulunamadı", icon: "questionmark.circle.fill", tint: .orange) {
                NotchViewModel.shared.show(.projects)
            }
        } else {
            states[id]?.status = .crashed(code)
            states[id]?.logs.append("— çıkış kodu \(code) —")
            NotchViewModel.shared.peek("\(name) hata verdi (kod \(code))", icon: "xmark.octagon.fill", tint: .red) {
                NotchViewModel.shared.show(.projects)
            }
        }
    }

    // MARK: Kısayollar

    func revealInFinder(_ p: Project) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p.path)]) }

    func openInTerminal(_ p: Project) {
        NSWorkspace.shared.open([URL(fileURLWithPath: p.path)],
                                withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }

    static let editors: [(name: String, bundleID: String)] = [
        ("Cursor", "com.todesktop.230313mzl4w4u92"),
        ("VS Code", "com.microsoft.VSCode"),
        ("Zed", "dev.zed.Zed"),
        ("Xcode", "com.apple.dt.Xcode"),
    ]

    func availableEditors() -> [(name: String, url: URL)] {
        Self.editors.compactMap { e in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: e.bundleID).map { (e.name, $0) }
        }
    }

    func open(_ p: Project, with app: URL) {
        NSWorkspace.shared.open([URL(fileURLWithPath: p.path)], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
