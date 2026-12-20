import Foundation

/// Bir proje klasörü için olası çalıştırma komutlarından biri.
struct CommandSuggestion: Identifiable, Hashable {
    var id: String { command }
    let command: String
    let title: String
    let source: String
    let icon: String
    var score: Int
}

/// Klasöre, alt klasörlere ve README'ye bakarak projeyi nasıl çalıştıracağını tahmin eder.
/// Tek bir tahmin yerine puanlanmış bir liste döner; en yüksek puanlı olan varsayılan olur.
enum CommandDetector {
    private static let fm = FileManager.default
    private static let skipDirs: Set<String> = [
        "node_modules", ".git", ".venv", "venv", "env", ".env", "dist", "build", ".next", ".nuxt", "out",
        "__pycache__", "Pods", "DerivedData", ".build", "target", "vendor", ".idea", ".vscode", ".claude",
        "coverage", "tmp", "logs", "backups", "_to_delete", "android", "ios", "linux", "windows", "macos",
        "media", "static", "assets", "images", "data", "veri", "docs", "test", "tests",
    ]

    static func best(at root: URL) -> String { suggestions(at: root).first?.command ?? "" }

    /// Her statik site için klasör yoluna göre sabit, kendine ait bir port (8100–8899).
    /// Hepsi 8000'i kullanınca tarayıcı önbelleği bir projenin sayfasını diğerinde gösteriyordu.
    static func staticPort(for path: String) -> Int {
        var h: UInt32 = 2166136261
        for b in path.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        return 8100 + Int(h % 800)
    }

    static func suggestions(at root: URL) -> [CommandSuggestion] {
        var all: [CommandSuggestion] = []
        all += claudeLaunch(root)
        all += scan(root, root: root, depth: 0)
        for sub in subdirs(root) {
            all += scan(sub, root: root, depth: 1)
            for sub2 in subdirs(sub).prefix(15) { all += scan(sub2, root: root, depth: 2) }
        }
        all += readme(root)

        var best: [String: CommandSuggestion] = [:]
        for s in all where (best[s.command]?.score ?? .min) < s.score { best[s.command] = s }
        return best.values.sorted { $0.score != $1.score ? $0.score > $1.score : $0.command < $1.command }
    }

    // MARK: Yardımcılar

    private static func has(_ dir: URL, _ f: String) -> Bool { fm.fileExists(atPath: dir.appendingPathComponent(f).path) }

    private static func read(_ url: URL, limit: Int = 64_000) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let d = try? h.read(upToCount: limit) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }

    private static func subdirs(_ dir: URL) -> [URL] {
        let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return items.filter {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                && !skipDirs.contains($0.lastPathComponent)
                && !$0.pathExtension.hasSuffix("proj") && $0.pathExtension != "app"
        }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
        .prefix(30).map { $0 }
    }

    /// Kabukta güvenli yazım; gerekmiyorsa tırnak koymaz.
    static func q(_ s: String) -> String {
        s.range(of: "^[A-Za-z0-9_./:=@%+-]+$", options: .regularExpression) != nil ? s : Shell.quote(s)
    }

    /// Alt klasördeki komutun başına `cd x &&` ekler.
    private static func cdPrefix(_ dir: URL, root: URL) -> String {
        let rel = String(dir.path.dropFirst(root.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return rel.isEmpty ? "" : "cd \(q(rel)) && "
    }

    /// Klasörde ya da üst klasörlerde bir sanal ortam varsa onun python'unu kullanır.
    private static func python(_ dir: URL, root: URL) -> String {
        var cur = dir
        var ups = ""
        while true {
            for v in [".venv", "venv", "env"] where fm.isExecutableFile(atPath: cur.appendingPathComponent("\(v)/bin/python").path) {
                return "\(ups)\(v)/bin/python"
            }
            if cur.path == root.path || cur.pathComponents.count <= root.pathComponents.count { break }
            cur = cur.deletingLastPathComponent()
            ups += "../"
        }
        return "python3"
    }

    // MARK: Kaynaklar

    /// Claude Code'un `.claude/launch.json` dosyası: projede açıkça tanımlanmış başlatma komutu.
    private static func claudeLaunch(_ root: URL) -> [CommandSuggestion] {
        guard let data = try? Data(contentsOf: root.appendingPathComponent(".claude/launch.json")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let confs = json["configurations"] as? [[String: Any]] else { return [] }
        var out: [CommandSuggestion] = []
        for (i, c) in confs.enumerated() {
            guard let exe = c["runtimeExecutable"] as? String else { continue }
            let args = (c["runtimeArgs"] as? [String]) ?? []
            var cmd = ([exe] + args).map(q).joined(separator: " ")
            if let cwd = c["cwd"] as? String, !cwd.isEmpty, cwd != "." { cmd = "cd \(q(cwd)) && " + cmd }
            out.append(CommandSuggestion(command: cmd, title: (c["name"] as? String) ?? exe,
                                         source: "launch.json", icon: "sparkles", score: 100 - i))
        }
        // Birden çok servis varsa (backend + frontend gibi) hepsini birlikte başlatma seçeneği
        if out.count >= 2 {
            let all = out.prefix(4).map { "(\($0.command))" }.joined(separator: " & ") + " & wait"
            out.append(CommandSuggestion(command: all, title: "Hepsini birlikte (\(out.prefix(4).map(\.title).joined(separator: " + ")))",
                                         source: "launch.json", icon: "square.stack.3d.up.fill", score: 90))
        }
        return out
    }

    private static func scan(_ dir: URL, root: URL, depth: Int) -> [CommandSuggestion] {
        var out: [CommandSuggestion] = []
        let cd = cdPrefix(dir, root: root)
        let sport = staticPort(for: root.path)
        let penalty = depth * 12
        let place = depth == 0 ? "" : "\(dir.lastPathComponent) · "
        func add(_ cmd: String, _ title: String, _ source: String, _ icon: String, _ score: Int) {
            out.append(CommandSuggestion(command: cd + cmd, title: place + title, source: source, icon: icon, score: score - penalty))
        }

        // Node / Bun / Deno
        if has(dir, "package.json"),
           let data = try? Data(contentsOf: dir.appendingPathComponent("package.json")),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var runner = "npm run"
            if has(dir, "bun.lockb") || has(dir, "bun.lock") { runner = "bun run" }
            else if has(dir, "pnpm-lock.yaml") { runner = "pnpm" }
            else if has(dir, "yarn.lock") { runner = "yarn" }
            let scripts = (json["scripts"] as? [String: Any]) ?? [:]
            let weights = ["dev": 92, "start": 88, "serve": 82, "develop": 82, "preview": 60, "watch": 50,
                           "build": 32, "test": 26, "lint": 12]
            for name in scripts.keys where !name.hasPrefix("pre") && !name.hasPrefix("post") && name != "prepare" {
                add("\(runner) \(name)", name, "package.json", "shippingbox", weights[name] ?? 40)
            }
            if scripts.isEmpty, let main = json["main"] as? String { add("node \(q(main))", "main", "package.json", "shippingbox", 60) }
        }
        if let txt = read(dir.appendingPathComponent("deno.json")),
           let json = try? JSONSerialization.jsonObject(with: Data(txt.utf8)) as? [String: Any],
           let tasks = json["tasks"] as? [String: Any] {
            for name in tasks.keys { add("deno task \(name)", name, "deno.json", "shippingbox", name == "dev" || name == "start" ? 88 : 45) }
        }

        // Python
        let py = python(dir, root: root)
        if has(dir, "manage.py") { add("\(py) manage.py runserver", "Django sunucusu", "manage.py", "server.rack", 90) }
        let pyFiles = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".py") }.sorted()
        let entryNames: Set = ["main.py", "app.py", "server.py", "run.py", "api.py", "bot.py", "streamlit_app.py"]
        for f in pyFiles.prefix(12) where f != "manage.py" && f != "setup.py" && !f.hasPrefix("test_") {
            let src = read(dir.appendingPathComponent(f), limit: 16_000) ?? ""
            let isEntry = entryNames.contains(f)
            if src.contains("import streamlit") {
                add("\(py) -m streamlit run \(q(f))", "Streamlit · \(f)", f, "chart.xyaxis.line", 86)
            } else if src.contains("FastAPI("), !src.contains("uvicorn.run") {
                add("\(py) -m uvicorn \(f.dropLast(3)):app --reload", "FastAPI · \(f)", f, "server.rack", 84)
            } else if depth == 0 || isEntry {
                let runnable = src.contains("__main__") || src.contains("app.run(") || src.contains("uvicorn.run")
                add("\(py) \(q(f))", f, "Python", "terminal", isEntry ? 72 : (runnable ? 46 : 34))
            }
        }

        // Kabuk betikleri (calistir.sh, start.sh …)
        let shFiles = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".sh") }.sorted()
        for f in shFiles.prefix(6) {
            let lower = f.lowercased()
            let strong = ["run", "start", "dev", "serve", "calistir", "çalıştır", "baslat", "başlat"].contains { lower.contains($0) }
            add("bash \(q(f))", f, "Betik", "scroll", strong ? 86 : 40)
        }

        // Diğer ekosistemler
        if has(dir, "Procfile"), let txt = read(dir.appendingPathComponent("Procfile")) {
            for line in txt.split(whereSeparator: \.isNewline) {
                let parts = line.split(separator: ":", maxSplits: 1)
                if parts.count == 2 { add(parts[1].trimmingCharacters(in: .whitespaces), String(parts[0]), "Procfile", "list.bullet", parts[0] == "web" ? 80 : 50) }
            }
        }
        if has(dir, "artisan") { add("php artisan serve", "Laravel", "artisan", "server.rack", 88) }
        else if has(dir, "index.php") { add("php -S localhost:8000", "PHP sunucusu", "index.php", "server.rack", 60) }
        if has(dir, "Cargo.toml") { add("cargo run", "Rust", "Cargo.toml", "gearshape.2", 82) }
        if has(dir, "go.mod") { add("go run .", "Go", "go.mod", "gearshape.2", 82) }
        if has(dir, "Package.swift") { add("swift run", "Swift paketi", "Package.swift", "swift", 76) }
        if has(dir, "pubspec.yaml") {
            add("flutter run -d macos", "Flutter · macOS", "pubspec.yaml", "iphone", 76)
            add("flutter run -d chrome", "Flutter · web", "pubspec.yaml", "iphone", 60)
        }
        if has(dir, "Gemfile") && (has(dir, "bin/rails") || has(dir, "config.ru")) { add("bin/rails server", "Rails", "Gemfile", "server.rack", 84) }
        if let csproj = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).first(where: { $0.hasSuffix(".csproj") }) {
            add("dotnet run --project \(q(csproj))", ".NET", csproj, "gearshape.2", 76)
        }
        let spring = (read(dir.appendingPathComponent("pom.xml")) ?? read(dir.appendingPathComponent("build.gradle")) ?? read(dir.appendingPathComponent("build.gradle.kts")) ?? "").contains("spring-boot")
        if has(dir, "pom.xml") { add(spring ? "mvn spring-boot:run" : "mvn compile exec:java", "Maven", "pom.xml", "cup.and.saucer", spring ? 80 : 50) }
        if has(dir, "gradlew") { add(spring ? "./gradlew bootRun" : "./gradlew run", "Gradle", "gradlew", "cup.and.saucer", spring ? 80 : 55) }
        for f in ["compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml"] where has(dir, f) {
            add("docker compose -f \(f) up", "Docker Compose", f, "shippingbox.fill", 62)
            break
        }
        if has(dir, "Makefile"), let txt = read(dir.appendingPathComponent("Makefile")) {
            let re = try! NSRegularExpression(pattern: "^([A-Za-z0-9_-]+):(?!=)", options: .anchorsMatchLines)
            let names = re.matches(in: txt, range: NSRange(txt.startIndex..., in: txt)).compactMap { Range($0.range(at: 1), in: txt).map { String(txt[$0]) } }
            for n in names.prefix(10) {
                let s = ["run", "dev", "start", "serve", "up"].contains(n) ? 70 : (n == "all" ? 45 : 30)
                add("make \(n)", n, "Makefile", "hammer", s)
            }
        }

        // Statik site: kökte ya da site/public/docs gibi bir klasörde index.html
        if !has(dir, "package.json") {
            let parent = dir.deletingLastPathComponent()
            let isTemplate = depth > 0 && (has(parent, "package.json") || has(parent, "pubspec.yaml")
                || (depth == 1 && ["site", "public", "www", "web", "docs", "dist", "html"].contains(dir.lastPathComponent)))
            if has(dir, "index.html") && !isTemplate { add("python3 -m http.server \(sport)", "Siteyi yayınla", "index.html", "globe", 55) }
            if depth == 0 {
                for f in ["site", "public", "www", "web", "docs", "dist", "html"] where has(dir, "\(f)/index.html") {
                    add("python3 -m http.server \(sport) --directory \(f)", "Siteyi yayınla · \(f)/", "index.html", "globe", 58)
                }
            }
        }
        return out
    }

    /// README'deki kod bloklarından çalıştırma komutlarını çıkarır.
    private static func readme(_ root: URL) -> [CommandSuggestion] {
        guard let name = ["README.md", "readme.md", "Readme.md", "README.MD", "README"].first(where: { has(root, $0) }),
              let txt = read(root.appendingPathComponent(name)) else { return [] }
        let tools = ["python", "python3", ".venv/", "venv/", "node ", "npm ", "npx ", "yarn", "pnpm", "bun ", "deno ",
                     "go run", "cargo ", "docker ", "make", "flutter ", "dotnet ", "php ", "java ", "mvn ", "./gradlew",
                     "uvicorn", "flask ", "streamlit", "bin/rails", "rails ", "bundle exec", "swift run", "bash ", "sh ", "./"]
        let skip = ["install", "git clone", "-m venv", "virtualenv", "mkdir", "export ", "source ", "brew ", "curl ",
                    "chmod", "rm ", "pip ", "pip3 ", "npm i ", "cp ", "mv "]
        let good = ["run", "serve", "start", "dev", "http.server", " up", "runserver", "streamlit", "uvicorn"]
        let goodHead = ["çalıştır", "calistir", "başlat", "baslat", "run", "start", "açmak", "aç", "serve", "kullanım", "usage", "site", "geliştirme", "development"]
        let badHead = ["kurulum", "install", "setup", "deploy", "test", "build", "veri", "data"]

        var out: [CommandSuggestion] = []
        var heading = ""
        var inBlock = false
        var shellBlock = false
        for raw in txt.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if inBlock { inBlock = false } else {
                    inBlock = true
                    let lang = line.dropFirst(3).lowercased()
                    shellBlock = ["", "bash", "sh", "shell", "zsh", "console", "terminal", "cmd"].contains(lang)
                }
                continue
            }
            if !inBlock {
                if line.hasPrefix("#") { heading = line.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) }
                continue
            }
            guard shellBlock else { continue }
            var cmd = line
            for p in ["$ ", "% ", "> "] where cmd.hasPrefix(p) { cmd = String(cmd.dropFirst(p.count)) }
            if let r = cmd.range(of: #"\s+#\s"#, options: .regularExpression) { cmd = String(cmd[..<r.lowerBound]) }
            cmd = cmd.trimmingCharacters(in: .whitespaces)
            let lower = cmd.lowercased()
            // "cd frontend && npm run dev" gibi satırlarda asıl komuta bak
            var body = lower
            if let r = body.range(of: #"^cd\s+\S+\s*&&\s*"#, options: .regularExpression) { body = String(body[r.upperBound...]) }
            // Birden fazla satıra bölünmüş ya da yarım kalmış komutları alma
            let balanced = cmd.filter { $0 == "\"" }.count % 2 == 0 && cmd.filter { $0 == "'" }.count % 2 == 0
            guard balanced, !cmd.hasSuffix("\\"), !cmd.isEmpty, !cmd.hasPrefix("#"), cmd.count < 200,
                  tools.contains(where: { body.hasPrefix($0) }),
                  !skip.contains(where: { lower.contains($0) }) else { continue }
            guard body == lower ? validAtRoot(cmd, root) : true else { continue }
            let h = heading.lowercased()
            var score = 45
            if good.contains(where: { lower.contains($0) }) { score += 28 }
            if goodHead.contains(where: { h.contains($0) }) { score += 15 }
            if badHead.contains(where: { h.contains($0) }) { score -= 12 }
            out.append(CommandSuggestion(command: cmd, title: heading.isEmpty ? "README" : heading,
                                         source: "README", icon: "doc.text", score: score))
        }
        return Array(out.prefix(12))
    }

    /// README komutu proje kökünden çalıştırıldığında gerçekten çalışabilir mi?
    /// (README'de çoğu zaman öncesinde ayrı bir `cd backend` satırı olur.)
    private static func validAtRoot(_ cmd: String, _ root: URL) -> Bool {
        let parts = cmd.split(separator: " ").map(String.init)
        guard let tool = parts.first else { return false }
        let hasPrefixFlag = cmd.contains("--prefix") || cmd.contains("--project") || cmd.contains("--cwd")
        if ["npm", "yarn", "pnpm", "bun"].contains(tool), !hasPrefixFlag, !has(root, "package.json") { return false }
        if tool == "dotnet", !hasPrefixFlag,
           !((try? fm.contentsOfDirectory(atPath: root.path)) ?? []).contains(where: { $0.hasSuffix(".csproj") }) { return false }
        if tool == "cargo", !has(root, "Cargo.toml") { return false }
        if tool == "flutter", !has(root, "pubspec.yaml") { return false }
        if parts.starts(with: ["go", "run"]), !has(root, "go.mod") { return false }
        // Adı geçen dosyalar (betik, .py, .jar, -f compose.yml …) kökte var olmalı
        for t in parts.dropFirst() + [tool] {
            let looksLikeFile = t.hasPrefix("./") || [".py", ".sh", ".js", ".ts", ".jar", ".yml", ".yaml"].contains { t.hasSuffix($0) }
            if looksLikeFile, !t.contains("://"), !has(root, t.hasPrefix("./") ? String(t.dropFirst(2)) : t) { return false }
        }
        return true
    }

    // MARK: Proje keşfi

    /// Bir klasör proje gibi görünüyor mu?
    static func looksLikeProject(_ dir: URL) -> Bool {
        let markers = ["package.json", "manage.py", "Cargo.toml", "go.mod", "Package.swift", "pubspec.yaml", "requirements.txt",
                       "pyproject.toml", "Gemfile", "composer.json", "artisan", "pom.xml", "gradlew", "Makefile", "Procfile",
                       "compose.yml", "compose.yaml", "docker-compose.yml", "index.html", ".claude/launch.json", "main.py", "app.py", ".git"]
        return markers.contains { has(dir, $0) }
    }

    /// Masaüstü ve yaygın geliştirici klasörlerindeki projeleri bulur.
    static func discover(excluding existing: Set<String>) -> [(url: URL, command: String)] {
        let home = fm.homeDirectoryForCurrentUser
        let roots = ["Desktop", "Developer", "Projects", "projects", "Code", "code", "dev", "src", "Sites", "Documents/GitHub", "Documents/Projects"]
            .map { home.appendingPathComponent($0) }
            .filter { fm.fileExists(atPath: $0.path) }
        var found: [(URL, String)] = []
        var seen = Set<String>()
        for r in roots {
            let items = (try? fm.contentsOfDirectory(at: r, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
            for d in items where (try? d.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                let path = d.resolvingSymlinksInPath().path
                guard !existing.contains(d.path), !seen.contains(path), !["node_modules", "app"].contains(d.pathExtension.isEmpty ? d.lastPathComponent : d.pathExtension) else { continue }
                let cmd = best(at: d)
                if !cmd.isEmpty || looksLikeProject(d) {
                    seen.insert(path)
                    found.append((d, cmd))
                }
            }
        }
        return found.sorted { $0.0.lastPathComponent.localizedStandardCompare($1.0.lastPathComponent) == .orderedAscending }
    }
}
