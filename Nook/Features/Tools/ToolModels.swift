import AppKit
import EventKit
import IOKit.pwr_mgt
import SwiftUI
import UniformTypeIdentifiers

enum ToolPage: String {
    case clipboard, shelf, awake, timer, notes, ports, calendar
}

final class ToolsNavigation: ObservableObject {
    static let shared = ToolsNavigation()
    @Published var page: ToolPage?
}

// MARK: Pano geçmişi

final class ClipboardHistory: ObservableObject {
    static let shared = ClipboardHistory()
    @Published private(set) var items: [String] = []
    private var lastCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var skipNext = false

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastCount else { return }
        lastCount = pb.changeCount
        if skipNext { skipNext = false; return }
        // Parola yöneticilerinin "gizli" işaretli kopyalarını kaydetme.
        if pb.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true { return }
        guard let s = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
        items.removeAll { $0 == s }
        items.insert(s, at: 0)
        if items.count > 30 { items.removeLast(items.count - 30) }
    }

    func copy(_ s: String) {
        skipNext = true
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        items.removeAll { $0 == s }
        items.insert(s, at: 0)
        NotchViewModel.shared.peek("Kopyalandı", icon: "doc.on.clipboard.fill", tint: .blue)
    }

    func clear() { items.removeAll() }
}

// MARK: Dosya rafı

final class FileShelf: ObservableObject {
    static let shared = FileShelf()
    @Published private(set) var files: [URL] = []

    func add(_ providers: [NSItemProvider]) {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                DispatchQueue.main.async {
                    if !self.files.contains(url) { self.files.append(url) }
                }
            }
        }
    }

    func remove(_ url: URL) { files.removeAll { $0 == url } }
    func clear() { files.removeAll() }

    func airDrop() {
        guard !files.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        service.perform(withItems: files)
    }
}

// MARK: Uyanık tut

final class KeepAwake: ObservableObject {
    static let shared = KeepAwake()
    @Published private(set) var until: Date?
    @Published private(set) var isActive = false
    private var assertion: IOPMAssertionID = 0
    private var timer: Timer?

    /// minutes == nil → süresiz
    func start(minutes: Int?) {
        stop()
        let reason = "Eave: Mac'i uyanık tut" as CFString
        let r = IOPMAssertionCreateWithName(kIOPMAssertionTypeNoDisplaySleep as CFString,
                                            IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &assertion)
        guard r == kIOReturnSuccess else { return }
        isActive = true
        if let minutes {
            until = Date().addingTimeInterval(TimeInterval(minutes * 60))
            timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
                self?.stop()
                NotchViewModel.shared.peek("Uyanık tutma sona erdi", icon: "moon.zzz.fill", tint: .indigo)
            }
        } else {
            until = nil
        }
        NotchViewModel.shared.peek(minutes.map { "\($0) dk uyanık kalacak" } ?? "Mac uyanık kalacak", icon: "cup.and.saucer.fill", tint: .brown)
    }

    func stop() {
        timer?.invalidate()
        if isActive { IOPMAssertionRelease(assertion) }
        isActive = false
        until = nil
    }
}

// MARK: Zamanlayıcı

final class TimerModel: ObservableObject {
    static let shared = TimerModel()
    @Published private(set) var remaining = 25 * 60
    @Published private(set) var total = 25 * 60
    @Published private(set) var isRunning = false
    @Published private(set) var label = "Pomodoro"
    private var timer: Timer?

    var progress: Double { total == 0 ? 0 : 1 - Double(remaining) / Double(total) }

    func set(minutes: Int, label: String) {
        pause()
        total = minutes * 60
        remaining = total
        self.label = label
    }

    func start() {
        guard !isRunning, remaining > 0 else { return }
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    }

    func pause() {
        timer?.invalidate()
        isRunning = false
    }

    func reset() {
        pause()
        remaining = total
    }

    private func tick() {
        remaining -= 1
        if remaining <= 0 {
            pause()
            remaining = 0
            NSSound(named: "Glass")?.play()
            NotchViewModel.shared.peek("\(label) bitti", icon: "bell.fill", tint: .orange)
        }
    }
}

// MARK: Takvim

struct CalendarEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let color: Color
    let joinURL: URL?
}

final class CalendarModel: ObservableObject {
    static let shared = CalendarModel()
    @Published private(set) var events: [CalendarEvent] = []
    @Published private(set) var authorized = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    private let store = EKEventStore()
    private var timer: Timer?
    private var notified: Set<String> = []
    private static let linkRegex = try! NSRegularExpression(
        pattern: "https?://[^\\s<>\"]*(zoom\\.us|meet\\.google\\.com|teams\\.microsoft\\.com|webex\\.com|whereby\\.com)[^\\s<>\"]*")

    func startIfAuthorized() {
        guard authorized else { return }
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func requestAccess() {
        store.requestFullAccessToEvents { granted, _ in
            DispatchQueue.main.async {
                self.authorized = granted
                if granted { self.startIfAuthorized() }
            }
        }
    }

    func refresh() {
        let now = Date()
        let end = Calendar.current.date(byAdding: .hour, value: 24, to: now)!
        let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-30 * 60), end: end, calendars: nil)
        events = store.events(matching: pred)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(6)
            .map { e in
                CalendarEvent(id: e.eventIdentifier ?? UUID().uuidString, title: e.title ?? "Etkinlik",
                              start: e.startDate, end: e.endDate,
                              color: Color(nsColor: e.calendar?.color ?? .systemBlue),
                              joinURL: Self.findLink(in: [e.url?.absoluteString, e.location, e.notes]))
            }
        for e in events where !notified.contains(e.id) {
            let mins = e.start.timeIntervalSince(now) / 60
            if mins > 0 && mins <= 5 {
                notified.insert(e.id)
                NotchViewModel.shared.peek("\(Int(mins.rounded(.up))) dk sonra: \(e.title)", icon: "calendar", tint: .red) {
                    if let u = e.joinURL { NSWorkspace.shared.open(u) } else { NotchViewModel.shared.show(.tools) }
                }
            }
        }
    }

    private static func findLink(in texts: [String?]) -> URL? {
        for case let t? in texts {
            let ns = t as NSString
            if let m = linkRegex.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) {
                return URL(string: ns.substring(with: m.range))
            }
        }
        return nil
    }
}

// MARK: Port izleyici

struct ListeningPort: Identifiable, Hashable {
    var id: String { "\(pid)-\(port)" }
    let port: Int
    let pid: Int32
    let command: String
}

final class PortMonitor: ObservableObject {
    static let shared = PortMonitor()
    @Published private(set) var ports: [ListeningPort] = []
    @Published private(set) var loading = false

    func refresh() {
        loading = true
        Shell.runAsync("/usr/sbin/lsof -nP -iTCP -sTCP:LISTEN") { out in
            var seen = Set<String>()
            var result: [ListeningPort] = []
            for line in out.split(separator: "\n").dropFirst() {
                let cols = line.split(separator: " ", omittingEmptySubsequences: true)
                guard cols.count >= 9, let pid = Int32(cols[1]) else { continue }
                let name = cols[cols.count - 2]
                guard let portStr = name.split(separator: ":").last, let port = Int(portStr) else { continue }
                let item = ListeningPort(port: port, pid: pid, command: String(cols[0]).replacingOccurrences(of: "\\x20", with: " "))
                if seen.insert(item.id).inserted { result.append(item) }
            }
            self.ports = result.sorted { $0.port < $1.port }
            self.loading = false
        }
    }

    func kill(_ p: ListeningPort) {
        Darwin.kill(p.pid, SIGTERM)
        NotchViewModel.shared.peek(":\(p.port) kapatıldı (\(p.command))", icon: "xmark.circle.fill", tint: .red)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.refresh() }
    }
}

// MARK: Renk seçici

final class ColorPickerTool: ObservableObject {
    static let shared = ColorPickerTool()
    @Published private(set) var recent: [String] = []
    private let sampler = NSColorSampler()

    func pick() {
        NotchViewModel.shared.close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            self.sampler.show { color in
                guard let c = color?.usingColorSpace(.sRGB) else { return }
                let hex = String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)),
                                 Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
                self.copy(hex)
                self.recent.removeAll { $0 == hex }
                self.recent.insert(hex, at: 0)
                if self.recent.count > 8 { self.recent.removeLast() }
            }
        }
    }

    func copy(_ hex: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(hex, forType: .string)
        NotchViewModel.shared.peek("\(hex) kopyalandı", icon: "eyedropper.full", tint: Color(hex: hex) ?? .blue)
    }
}

extension Color {
    init?(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// MARK: Hızlı not

final class QuickNote: ObservableObject {
    static let shared = QuickNote()
    @Published var text: String { didSet { UserDefaults.standard.set(text, forKey: "quickNote") } }
    private init() { text = UserDefaults.standard.string(forKey: "quickNote") ?? "" }
}
