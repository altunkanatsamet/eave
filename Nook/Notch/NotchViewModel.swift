import SwiftUI

enum NotchTab: String, CaseIterable, Identifiable {
    case projects, media, tools, system
    var id: String { rawValue }
    var title: String {
        switch self {
        case .projects: "Projeler"
        case .media: "Medya"
        case .tools: "Araçlar"
        case .system: "Sistem"
        }
    }
    var icon: String {
        switch self {
        case .projects: "hammer.fill"
        case .media: "play.rectangle.fill"
        case .tools: "square.grid.2x2.fill"
        case .system: "slider.horizontal.3"
        }
    }
}

struct Peek: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let icon: String
    let tint: Color
    var action: (() -> Void)?
    static func == (a: Peek, b: Peek) -> Bool { a.id == b.id }
}

struct ScreenNotchInfo: Equatable {
    var hasNotch: Bool
    var notchSize: CGSize
    var menuBarHeight: CGFloat

    static let fallback = ScreenNotchInfo(hasNotch: false, notchSize: CGSize(width: 185, height: 32), menuBarHeight: 24)

    static func from(_ screen: NSScreen) -> ScreenNotchInfo {
        let top = screen.safeAreaInsets.top
        if top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            let w = screen.frame.width - l.width - r.width
            return ScreenNotchInfo(hasNotch: true, notchSize: CGSize(width: w, height: top), menuBarHeight: top)
        }
        var mb = screen.frame.maxY - screen.visibleFrame.maxY
        if mb <= 0 { mb = 24 }
        return ScreenNotchInfo(hasNotch: false, notchSize: CGSize(width: 185, height: mb + 8), menuBarHeight: mb)
    }
}

struct ShapeParams {
    var ear: CGFloat
    var top: CGFloat
    var bottom: CGFloat
    var offset: CGFloat
}

final class NotchViewModel: ObservableObject {
    static let shared = NotchViewModel()

    @Published private(set) var isOpen = false
    @Published private(set) var expandW = false
    @Published private(set) var expandH = false
    @Published private(set) var showContent = false
    @Published var tab: NotchTab = .projects
    @Published var peek: Peek?
    @Published var screen: ScreenNotchInfo = .fallback
    /// Not yazarken, kamera açıkken vb. fare çıkınca kapanmasın.
    @Published var isPinned = false
    @Published var isDropTargeted = false

    let settings = SettingsStore.shared
    private var peekWork: DispatchWorkItem?

    static let wingWidth: CGFloat = 64
    static let peekHeight: CGFloat = 30

    private var animation: Animation { settings.animation.animation }

    // MARK: Aç / kapat

    func open() {
        guard !isOpen else { return }
        isOpen = true
        let anim = animation
        switch settings.animation.order {
        case .together:
            withAnimation(anim) { expandW = true; expandH = true }
        case .widthFirst:
            withAnimation(anim) { expandW = true }
            after(0.09) { if self.isOpen { withAnimation(anim) { self.expandH = true } } }
        case .heightFirst:
            withAnimation(anim) { expandH = true }
            after(0.11) { if self.isOpen { withAnimation(anim) { self.expandW = true } } }
        }
        withAnimation(.easeOut(duration: 0.26).delay(0.1)) { showContent = true }
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        isPinned = false
        // Çentik kapanınca kamera ışığı yanık kalmasın (kayıt sürüyorsa kayıt devam eder).
        let cam = CameraRecorder.shared
        if cam.isPreviewing && !cam.isRecording { cam.closePreview() }
        let anim = animation
        withAnimation(.easeOut(duration: 0.1)) { showContent = false }
        switch settings.animation.order {
        case .together:
            withAnimation(anim) { expandW = false; expandH = false }
        case .widthFirst:
            withAnimation(anim) { expandH = false }
            after(0.09) { if !self.isOpen { withAnimation(anim) { self.expandW = false } } }
        case .heightFirst:
            withAnimation(anim) { expandW = false }
            after(0.11) { if !self.isOpen { withAnimation(anim) { self.expandH = false } } }
        }
    }

    private func after(_ s: Double, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: work)
    }

    func toggle() { isOpen ? close() : open() }

    func show(_ tab: NotchTab) {
        self.tab = tab
        open()
    }

    /// Çentik kapalıyken kısa bir haber gösterir.
    func peek(_ text: String, icon: String = "checkmark.circle.fill", tint: Color = .green, action: (() -> Void)? = nil) {
        peekWork?.cancel()
        withAnimation(animation) { peek = Peek(text: text, icon: icon, tint: tint, action: action) }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(self.animation) { self.peek = nil }
        }
        peekWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
    }

    // MARK: Canlı etkinlikler

    var leftActivity: Bool {
        guard settings.showLiveActivities else { return false }
        return ScreenRecorder.shared.isRecording || CameraRecorder.shared.isRecording
            || TimerModel.shared.isRunning || ProjectStore.shared.runningCount > 0
    }

    var rightActivity: Bool {
        guard settings.showLiveActivities else { return false }
        return NowPlayingModel.shared.track?.isPlaying == true || KeepAwake.shared.isActive
    }

    var hasWings: Bool { leftActivity || rightActivity }

    // MARK: Ölçüler

    var topBarHeight: CGFloat { max(screen.notchSize.height, 32) }
    /// Dantel saçak açıkken içerik biraz aşağı kayar.
    /// Süslerin salınımını süren dokunuşlar (fare değmesi, açılma, kapanma, bildirim).
    /// Dokunuşlar ayrı bir nesnede tutulur; böylece her dokunuşta çentiğin tüm içeriği baştan hesaplanmaz.
    func touch(x: CGFloat, power: CGFloat) { AccessoryTouch.shared.field.add(x: x, power: power) }

    var laceExtra: CGFloat { settings.accessory == .lace ? 24 : 0 }
    var openSize: CGSize { CGSize(width: 640, height: topBarHeight + 292 + laceExtra) }
    /// Yüzen buton modundaki panel boyutu.
    var floatingSize: CGSize { CGSize(width: 640, height: 44 + 292) }

    var baseClosedSize: CGSize {
        let n = screen.notchSize
        switch settings.shape {
        case .classic: return n
        case .island: return screen.hasNotch ? n : CGSize(width: 168, height: 30)
        case .wide: return CGSize(width: n.width + 110, height: screen.hasNotch ? n.height : 26)
        case .line: return screen.hasNotch ? n : CGSize(width: 130, height: 6)
        }
    }

    var closedSize: CGSize {
        var s = baseClosedSize
        if hasWings || peek != nil {
            s.height = max(s.height, screen.hasNotch ? screen.notchSize.height : 30)
        }
        if hasWings { s.width += Self.wingWidth * 2 }
        if peek != nil {
            s.width = max(s.width, 330)
            s.height += Self.peekHeight
        }
        return s
    }

    var currentSize: CGSize {
        CGSize(width: expandW ? openSize.width : closedSize.width,
               height: expandH ? openSize.height : closedSize.height)
    }

    var shapeParams: ShapeParams {
        let open = expandH || expandW
        let s = currentSize
        let floating = settings.shape == .island && !screen.hasNotch
        if floating {
            return ShapeParams(ear: 0, top: open ? 26 : s.height / 2, bottom: open ? 26 : s.height / 2, offset: 6)
        }
        if open { return ShapeParams(ear: 12, top: 0, bottom: 28, offset: 0) }
        switch settings.shape {
        case .line where !screen.hasNotch && !hasWings && peek == nil:
            return ShapeParams(ear: 0, top: 0, bottom: 3, offset: 0)
        default:
            let r = min(s.height * 0.36, 14)
            return ShapeParams(ear: 6, top: 0, bottom: peek != nil ? 16 : r, offset: 0)
        }
    }

    /// Çentiksiz ekranda kullanıcı sahte çentiği gizlediyse kapalı halde görünmez.
    var isHiddenWhenClosed: Bool {
        if settings.mode == .floating { return true }
        return !isOpen && !screen.hasNotch && !settings.showFakeNotch && !hasWings && peek == nil
    }

    /// Farenin çentiği "yakaladığı" alan (pencere koordinatlarında, üst ortaya göre).
    var hitSize: CGSize {
        if isOpen {
            return CGSize(width: openSize.width + 24, height: openSize.height + 12)
        }
        let s = closedSize
        return CGSize(width: max(s.width + 16, 220), height: max(s.height + shapeParams.offset + 4, screen.menuBarHeight + 6))
    }
}
