import SwiftUI
import UniformTypeIdentifiers

struct ToolsTab: View {
    @ObservedObject private var nav = ToolsNavigation.shared
    @ObservedObject private var shelf = FileShelf.shared
    @ObservedObject private var awake = KeepAwake.shared
    @ObservedObject private var timer = TimerModel.shared
    @ObservedObject private var clipboard = ClipboardHistory.shared
    @ObservedObject private var calendar = CalendarModel.shared
    @ObservedObject private var colors = ColorPickerTool.shared

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        Group {
            switch nav.page {
            case .clipboard: ClipboardPage()
            case .shelf: ShelfPage()
            case .awake: AwakePage()
            case .timer: TimerPage()
            case .notes: NotesPage()
            case .ports: PortsPage()
            case .calendar: CalendarPage()
            case nil: grid
            }
        }
        .transition(.opacity)
    }

    private func go(_ p: ToolPage) { withAnimation(.snappy(duration: 0.2)) { nav.page = p } }

    private var grid: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: columns, spacing: 8) {
                NookTile(symbol: "doc.on.clipboard", title: "Pano", subtitle: "\(clipboard.items.count) öğe") { go(.clipboard) }
                NookTile(symbol: "tray.full", title: "Dosya rafı", subtitle: shelf.files.isEmpty ? "Sürükle bırak" : "\(shelf.files.count) dosya",
                         active: !shelf.files.isEmpty, tint: .blue) { go(.shelf) }
                NookTile(symbol: "cup.and.saucer", title: "Uyanık tut", subtitle: awakeSubtitle, active: awake.isActive, tint: .brown) { go(.awake) }
                NookTile(symbol: "timer", title: "Zamanlayıcı", subtitle: timer.isRunning ? timer.remaining.mmss : timer.label,
                         active: timer.isRunning, tint: .orange) { go(.timer) }
                NookTile(symbol: "eyedropper", title: "Renk seç", subtitle: colors.recent.first ?? "Ekrandan al") { colors.pick() }
                NookTile(symbol: "note.text", title: "Hızlı not", subtitle: "Otomatik kaydedilir") { go(.notes) }
                NookTile(symbol: "network", title: "Portlar", subtitle: "Dinleyen süreçler") { go(.ports) }
                NookTile(symbol: "calendar", title: "Takvim", subtitle: nextEventSubtitle) { go(.calendar) }
            }
            if !colors.recent.isEmpty {
                HStack(spacing: 6) {
                    Text("Son renkler").font(.system(size: 10)).foregroundStyle(.secondary)
                    ForEach(colors.recent, id: \.self) { hex in
                        Button { colors.copy(hex) } label: {
                            Circle().fill(Color(hex: hex) ?? .clear).frame(width: 16, height: 16)
                                .overlay(Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 0.5))
                        }
                        .buttonStyle(PressableStyle()).help(hex)
                    }
                    Spacer()
                }
            }
        }
    }

    private var awakeSubtitle: String {
        guard awake.isActive else { return "Kapalı" }
        guard let until = awake.until else { return "Süresiz" }
        return "\(Int(until.timeIntervalSinceNow / 60) + 1) dk"
    }

    private var nextEventSubtitle: String {
        guard calendar.authorized else { return "İzin gerekli" }
        guard let e = calendar.events.first(where: { $0.start > Date() }) else { return "Boş" }
        return e.start.formatted(date: .omitted, time: .shortened)
    }
}

private func back() { withAnimation(.snappy(duration: 0.2)) { ToolsNavigation.shared.page = nil } }

// MARK: Pano

private struct ClipboardPage: View {
    @ObservedObject private var clip = ClipboardHistory.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "Pano geçmişi", back: back) {
                if !clip.items.isEmpty { Button("Temizle") { clip.clear() }.buttonStyle(.bordered).controlSize(.small) }
            }
            if clip.items.isEmpty {
                EmptyState(symbol: "doc.on.clipboard", title: "Henüz bir şey kopyalamadın",
                           message: "Kopyaladığın metinler burada birikir. Tıklayınca tekrar kopyalanır.")
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(clip.items, id: \.self) { item in
                            Button { clip.copy(item) } label: {
                                Text(item).font(.system(size: 11.5)).lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .nookRow()
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }
}

// MARK: Dosya rafı

private struct ShelfPage: View {
    @ObservedObject private var shelf = FileShelf.shared
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "Dosya rafı", back: back) {
                if !shelf.files.isEmpty {
                    Button { shelf.airDrop() } label: { Label("AirDrop", systemImage: "airplayaudio") }
                        .buttonStyle(.bordered).controlSize(.small)
                    Button("Temizle") { shelf.clear() }.buttonStyle(.bordered).controlSize(.small)
                }
            }
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(targeted ? Color.accentColor : Color.primary.opacity(0.25))
                if shelf.files.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "tray.and.arrow.down").font(.system(size: 26, weight: .light))
                        Text("Dosyaları buraya ya da kapalı çentiğe sürükle").font(.system(size: 12, weight: .medium))
                        Text("Sonra istediğin yere sürükleyip bırakabilirsin.").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.secondary)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(shelf.files, id: \.self) { url in ShelfItem(url: url) }
                        }
                        .padding(14)
                    }
                    .scrollIndicators(.never)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                shelf.add(providers)
                return true
            }
        }
    }
}

private struct ShelfItem: View {
    let url: URL
    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable().frame(width: 52, height: 52)
            Text(url.lastPathComponent).font(.system(size: 10)).lineLimit(2).multilineTextAlignment(.center)
                .frame(width: 80)
        }
        .padding(6)
        .contentShape(Rectangle())
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .contextMenu {
            Button("Aç") { NSWorkspace.shared.open(url) }
            Button("Finder'da göster") { Folders.reveal(url) }
            Button("Raftan kaldır") { FileShelf.shared.remove(url) }
        }
        .help("Sürükleyip bırak, çift tıklayıp aç")
    }
}

// MARK: Uyanık tut

private struct AwakePage: View {
    @ObservedObject private var awake = KeepAwake.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SubpageHeader(title: "Uyanık tut", back: back)
            HStack(spacing: 12) {
                Image(systemName: awake.isActive ? "cup.and.saucer.fill" : "moon.zzz")
                    .font(.system(size: 28)).foregroundStyle(awake.isActive ? .brown : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(awake.isActive ? "Mac uyumayacak" : "Mac normal şekilde uyuyabilir").font(.system(size: 13, weight: .semibold))
                    if let until = awake.until {
                        Text("Bitiş: \(until.formatted(date: .omitted, time: .shortened))").font(.system(size: 11)).foregroundStyle(.secondary)
                    } else if awake.isActive {
                        Text("Sen kapatana kadar").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if awake.isActive { Button("Kapat") { awake.stop() }.buttonStyle(.bordered).controlSize(.small) }
            }
            .nookRow()
            HStack(spacing: 8) {
                NookTile(symbol: "15.circle", title: "15 dakika") { awake.start(minutes: 15) }
                NookTile(symbol: "1.circle", title: "1 saat") { awake.start(minutes: 60) }
                NookTile(symbol: "3.circle", title: "3 saat") { awake.start(minutes: 180) }
                NookTile(symbol: "infinity", title: "Süresiz") { awake.start(minutes: nil) }
            }
        }
    }
}

// MARK: Zamanlayıcı

private struct TimerPage: View {
    @ObservedObject private var timer = TimerModel.shared
    private let presets: [(Int, String)] = [(25, "Pomodoro"), (5, "Mola"), (10, "10 dk"), (15, "15 dk"), (45, "Odak")]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SubpageHeader(title: "Zamanlayıcı", back: back)
            HStack(spacing: 22) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 8)
                    Circle().trim(from: 0, to: timer.progress)
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: timer.progress)
                    VStack(spacing: 0) {
                        Text(timer.remaining.mmss).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(timer.label).font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 130, height: 130)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        ForEach(presets, id: \.1) { m, name in
                            Button(name) { timer.set(minutes: m, label: name) }
                                .buttonStyle(.bordered).controlSize(.small)
                        }
                    }
                    HStack(spacing: 8) {
                        Button { timer.isRunning ? timer.pause() : timer.start() } label: {
                            Label(timer.isRunning ? "Duraklat" : "Başlat", systemImage: timer.isRunning ? "pause.fill" : "play.fill")
                                .frame(width: 90)
                        }
                        .buttonStyle(.borderedProminent).tint(.orange)
                        Button { timer.reset() } label: { Label("Sıfırla", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(.bordered)
                    }
                    Text("Çalışırken süre kapalı çentikte de görünür.").font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 4)
        }
    }
}

// MARK: Not

private struct NotesPage: View {
    @ObservedObject private var note = QuickNote.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "Hızlı not", back: back) {
                Button { ClipboardHistory.shared.copy(note.text) } label: { Label("Kopyala", systemImage: "doc.on.doc") }
                    .buttonStyle(.bordered).controlSize(.small).disabled(note.text.isEmpty)
            }
            TextEditor(text: $note.text)
                .font(.system(size: 12.5))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.07)))
                .overlay(alignment: .topLeading) {
                    if note.text.isEmpty {
                        Text("Aklına geleni yaz…").font(.system(size: 12.5)).foregroundStyle(.tertiary)
                            .padding(.horizontal, 13).padding(.vertical, 8).allowsHitTesting(false)
                    }
                }
        }
        .onAppear { NotchViewModel.shared.isPinned = true }
        .onDisappear { NotchViewModel.shared.isPinned = false }
    }
}

// MARK: Portlar

private struct PortsPage: View {
    @ObservedObject private var monitor = PortMonitor.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "Dinleyen portlar", back: back) {
                IconButton(symbol: "arrow.clockwise", help: "Yenile") { monitor.refresh() }
            }
            if monitor.ports.isEmpty {
                EmptyState(symbol: "network", title: monitor.loading ? "Taranıyor…" : "Açık port yok",
                           message: "Bilgisayarında dinleyen sunucular burada listelenir.")
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(monitor.ports) { p in
                            HStack(spacing: 10) {
                                Text(":\(p.port)").font(.system(size: 12.5, weight: .semibold, design: .monospaced)).frame(width: 64, alignment: .leading)
                                Text(p.command).font(.system(size: 11.5)).lineLimit(1)
                                Text("pid \(p.pid)").font(.system(size: 10)).foregroundStyle(.secondary)
                                Spacer()
                                IconButton(symbol: "safari", help: "Tarayıcıda aç") {
                                    NSWorkspace.shared.open(URL(string: "http://localhost:\(p.port)")!)
                                }
                                IconButton(symbol: "xmark", help: "Süreci kapat", tint: .red) { monitor.kill(p) }
                            }
                            .nookRow()
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .onAppear { monitor.refresh() }
    }
}

// MARK: Takvim

private struct CalendarPage: View {
    @ObservedObject private var cal = CalendarModel.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SubpageHeader(title: "Sıradaki etkinlikler", back: back)
            if !cal.authorized {
                EmptyState(symbol: "calendar.badge.exclamationmark", title: "Takvim izni gerekli",
                           message: "Toplantılarını çentikte göstermek ve 5 dakika önce haber vermek için.",
                           buttonTitle: "İzin ver") { cal.requestAccess() }
            } else if cal.events.isEmpty {
                EmptyState(symbol: "calendar", title: "Önümüzdeki 24 saat boş", message: "Keyfine bak.")
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(cal.events) { e in
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 2).fill(e.color).frame(width: 4, height: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                                    Text("\(e.start.formatted(date: .omitted, time: .shortened)) – \(e.end.formatted(date: .omitted, time: .shortened))")
                                        .font(.system(size: 10.5)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let url = e.joinURL {
                                    Button("Katıl") { NSWorkspace.shared.open(url) }.buttonStyle(.borderedProminent).controlSize(.small)
                                }
                            }
                            .nookRow()
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .onAppear { if cal.authorized { cal.refresh() } }
    }
}
