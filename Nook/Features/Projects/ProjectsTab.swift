import SwiftUI

private enum ProjectRoute: Equatable {
    case list, logs(UUID), command(UUID), discover
}

struct ProjectsTab: View {
    @ObservedObject private var store = ProjectStore.shared
    @State private var route: ProjectRoute = .list

    private func go(_ r: ProjectRoute) { withAnimation(.snappy) { route = r } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch route {
            case .logs(let id):
                if let p = store.projects.first(where: { $0.id == id }) { LogView(project: p) { go(.list) } }
            case .command(let id):
                if let p = store.projects.first(where: { $0.id == id }) {
                    CommandPicker(project: p, back: { go(.list) }, showLogs: { go(.logs(id)) })
                }
            case .discover:
                DiscoverView { go(.list) }
            case .list:
                header
                if store.projects.isEmpty {
                    EmptyState(symbol: "folder.badge.plus", title: "İlk projeni ekle",
                               message: "Eave masaüstündeki ve geliştirici klasörlerindeki projeleri kendisi bulabilir.",
                               buttonTitle: "Projeleri bul") { go(.discover) }
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(store.projects) { p in
                                ProjectRow(project: p,
                                           showLogs: { go(.logs(p.id)) },
                                           pickCommand: { go(.command(p.id)) })
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
        }
        .onChange(of: store.projects.map(\.id)) { _, ids in
            switch route {
            case .logs(let id), .command(let id): if !ids.contains(id) { go(.list) }
            default: break
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Projeler").font(.system(size: 14, weight: .semibold))
            if !store.projects.isEmpty {
                Text("\(store.runningCount)/\(store.projects.count) çalışıyor")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button { go(.discover) } label: {
                Label("Projeleri bul", systemImage: "sparkle.magnifyingglass").font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.bordered).controlSize(.small)
            Button { store.addProjectViaPanel() } label: {
                Label("Klasör ekle", systemImage: "plus").font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.bordered).controlSize(.small)
        }
    }
}

private struct ProjectRow: View {
    let project: Project
    let showLogs: () -> Void
    let pickCommand: () -> Void
    @ObservedObject private var store = ProjectStore.shared

    var body: some View {
        let st = store.state(project)
        HStack(spacing: 10) {
            statusDot(st.status)
            VStack(alignment: .leading, spacing: 2) {
                Text(project.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Button(action: pickCommand) {
                    HStack(spacing: 4) {
                        if project.command.isEmpty {
                            Image(systemName: "wand.and.stars")
                            Text("Nasıl çalışacağını seç")
                        } else {
                            Text(project.command).font(.system(size: 10.5, design: .monospaced))
                            Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).opacity(0.6)
                        }
                    }
                    .font(.system(size: 10.5, weight: project.command.isEmpty ? .semibold : .regular))
                    .foregroundStyle(project.command.isEmpty ? Color.orange : Color.secondary)
                    .lineLimit(1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Çalıştırma komutunu değiştir")
            }
            Spacer(minLength: 6)

            if let port = st.port {
                Button { NSWorkspace.shared.open(URL(string: "http://localhost:\(port)")!) } label: {
                    HStack(spacing: 3) {
                        Text(":\(port)").monospacedDigit()
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(Capsule().fill(Color.green.opacity(0.2)))
                    .foregroundStyle(.green)
                }
                .buttonStyle(PressableStyle())
                .help("Tarayıcıda aç")
            }
            IconButton(symbol: "text.alignleft", help: "Loglar", action: showLogs)
            Button {
                if project.command.isEmpty && !st.isRunning { pickCommand() } else { store.toggle(project) }
            } label: {
                Image(systemName: st.isRunning ? "stop.fill" : "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(st.isRunning ? Color.red : Color.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(st.isRunning ? Color.red.opacity(0.2) : Color.green))
            }
            .buttonStyle(PressableStyle())
            .help(st.isRunning ? "Durdur" : "Çalıştır")
        }
        .nookRow()
        .contextMenu {
            Button("Komutu değiştir…", action: pickCommand)
            Button("Finder'da göster") { store.revealInFinder(project) }
            Button("Terminal'de aç") { store.openInTerminal(project) }
            ForEach(store.availableEditors(), id: \.name) { e in
                Button("\(e.name) ile aç") { store.open(project, with: e.url) }
            }
            Divider()
            Button("Kaldır", role: .destructive) { store.remove(project) }
        }
    }

    @ViewBuilder private func statusDot(_ s: RunState.Status) -> some View {
        switch s {
        case .running: PulsingDot(color: .green)
        case .crashed: Circle().fill(Color.red).frame(width: 7, height: 7)
        case .finished: Circle().fill(Color.blue).frame(width: 7, height: 7)
        case .stopped: Circle().fill(Color.secondary.opacity(0.5)).frame(width: 7, height: 7)
        }
    }
}

private struct LogView: View {
    let project: Project
    let back: () -> Void
    @ObservedObject private var store = ProjectStore.shared

    var body: some View {
        let st = store.state(project)
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "\(project.name) · loglar", back: back) {
                Button { store.toggle(project) } label: {
                    Label(st.isRunning ? "Durdur" : "Çalıştır", systemImage: st.isRunning ? "stop.fill" : "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.bordered).controlSize(.small)
                .tint(st.isRunning ? .red : .green)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(st.logs.enumerated()), id: \.offset) { i, line in
                            Text(line)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(line.hasPrefix("$") ? .green : .primary.opacity(0.85))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(i)
                        }
                    }
                    .padding(10)
                }
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))
                .onAppear { proxy.scrollTo(st.logs.count - 1, anchor: .bottom) }
                .onChange(of: st.logs.count) { _, n in proxy.scrollTo(n - 1, anchor: .bottom) }
            }
        }
    }
}

// MARK: Komut seçici

private struct CommandPicker: View {
    let project: Project
    let back: () -> Void
    let showLogs: () -> Void
    @ObservedObject private var store = ProjectStore.shared
    @ObservedObject private var vm = NotchViewModel.shared
    @State private var suggestions: [CommandSuggestion]?
    @State private var custom = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "\(project.name) nasıl çalışsın?", back: back) {
                Button { store.openInTerminal(project) } label: {
                    Label("Terminal", systemImage: "terminal").font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.bordered).controlSize(.small)
            }
            HStack(spacing: 6) {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.green)
                TextField("Kendi komutunu yaz, Enter ile kaydet ve çalıştır", text: $custom)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11, design: .monospaced))
                    .focused($focused)
                    .onSubmit { choose(custom, run: true) }
                if !custom.trimmingCharacters(in: .whitespaces).isEmpty {
                    IconButton(symbol: "play.fill", help: "Kaydet ve çalıştır", tint: .green) { choose(custom, run: true) }
                }
            }
            .padding(.horizontal, 10).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.3)))
            .onTapGesture { focused = true }

            if let list = suggestions {
                if list.isEmpty {
                    Text("Bu klasörde tanıdık bir proje dosyası bulamadım. Komutu yukarıya kendin yazabilirsin; Terminal'de nasıl çalıştırıyorsan aynısı.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                } else {
                    Text("Bulunan seçenekler").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary)
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(list) { s in row(s) }
                        }
                    }
                    .scrollIndicators(.never)
                }
            } else {
                HStack { Spacer(); ProgressView().controlSize(.small); Spacer() }.padding(.top, 20)
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            custom = project.command
            vm.isPinned = true
            let url = URL(fileURLWithPath: project.path)
            DispatchQueue.global(qos: .userInitiated).async {
                let found = CommandDetector.suggestions(at: url)
                DispatchQueue.main.async { withAnimation(.snappy) { suggestions = found } }
            }
        }
        .onDisappear { vm.isPinned = false }
    }

    private func row(_ s: CommandSuggestion) -> some View {
        let selected = s.command == project.command
        return HStack(spacing: 9) {
            Image(systemName: s.icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? Color.green : Color.secondary)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.07)))
            VStack(alignment: .leading, spacing: 1) {
                Text(s.command).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                Text("\(s.title) · \(s.source)").font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if selected {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
            }
            Button { choose(s.command, run: true) } label: {
                Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.green))
            }
            .buttonStyle(PressableStyle())
            .help("Seç ve çalıştır")
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(selected ? 0.1 : 0.04)))
        .contentShape(Rectangle())
        .onTapGesture { choose(s.command, run: false) }
    }

    private func choose(_ cmd: String, run: Bool) {
        let c = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !c.isEmpty else { return }
        let wasRunning = store.state(project).isRunning
        store.updateCommand(project, to: c)
        if run {
            guard let p = store.projects.first(where: { $0.id == project.id }) else { return }
            if wasRunning { store.stop(p) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (wasRunning ? 1.2 : 0)) { store.run(p) }
            showLogs()
        } else {
            back()
        }
    }
}

// MARK: Proje keşfi

private struct DiscoverView: View {
    let back: () -> Void
    @ObservedObject private var store = ProjectStore.shared
    @ObservedObject private var vm = NotchViewModel.shared
    @State private var found: [(url: URL, command: String)]?
    @State private var picked: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "Projeleri bul", back: back) {
                if let found, !found.isEmpty {
                    Button(picked.count == found.count ? "Hiçbiri" : "Tümü") {
                        picked = picked.count == found.count ? [] : Set(found.map(\.url.path))
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    Button {
                        store.add(urls: found.filter { picked.contains($0.url.path) }.map(\.url))
                        back()
                    } label: {
                        Label("\(picked.count) projeyi ekle", systemImage: "plus").font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                    .disabled(picked.isEmpty)
                }
            }
            if let found {
                if found.isEmpty {
                    EmptyState(symbol: "magnifyingglass", title: "Yeni proje bulunamadı",
                               message: "Masaüstü, Developer, Projects ve Code klasörlerine baktım. Başka bir yerdeyse klasörü kendin ekleyebilirsin.",
                               buttonTitle: "Klasör seç") { store.addProjectViaPanel() }
                } else {
                    Text("Masaüstü ve geliştirici klasörlerinde \(found.count) proje buldum")
                        .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary)
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(found, id: \.url.path) { item in
                                let on = picked.contains(item.url.path)
                                HStack(spacing: 9) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 14))
                                        .foregroundStyle(on ? Color.green : Color.secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.url.lastPathComponent).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                                        Text(item.command.isEmpty ? "komut sonra seçilebilir" : item.command)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    Text(item.url.deletingLastPathComponent().lastPathComponent)
                                        .font(.system(size: 9.5)).foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(on ? 0.09 : 0.04)))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if on { picked.remove(item.url.path) } else { picked.insert(item.url.path) }
                                }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            } else {
                VStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Klasörler taranıyor…").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity).padding(.top, 30)
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            vm.isPinned = true
            let existing = Set(store.projects.map(\.path))
            DispatchQueue.global(qos: .userInitiated).async {
                let list = CommandDetector.discover(excluding: existing)
                DispatchQueue.main.async {
                    withAnimation(.snappy) { found = list }
                    picked = Set(list.filter { !$0.command.isEmpty }.map(\.url.path))
                }
            }
        }
        .onDisappear { vm.isPinned = false }
    }
}
