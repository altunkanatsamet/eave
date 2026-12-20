import AppKit
import SwiftUI

// MARK: Mod

enum DisplayMode: String, CaseIterable, Identifiable {
    case notch, floating
    var id: String { rawValue }
    var title: String { self == .notch ? "Çentik" : "Yüzen buton" }
}

// MARK: Şekil

enum NotchStyle: String, CaseIterable, Identifiable {
    case classic, island, wide, line
    var id: String { rawValue }
    var title: String {
        switch self {
        case .classic: "Klasik çentik"
        case .island: "Ada"
        case .wide: "Geniş"
        case .line: "İnce çizgi"
        }
    }
    var symbol: String {
        switch self {
        case .classic: "rectangle.tophalf.inset.filled"
        case .island: "capsule.fill"
        case .wide: "rectangle.fill"
        case .line: "minus"
        }
    }
}

// MARK: Animasyon

enum NotchAnimation: String, CaseIterable, Identifiable {
    case spring, smooth, fast, liquid, elastic, curtain
    var id: String { rawValue }
    var title: String {
        switch self {
        case .spring: "Yaylı"
        case .smooth: "Yumuşak"
        case .fast: "Hızlı"
        case .liquid: "Sıvı"
        case .elastic: "Elastik"
        case .curtain: "Perde"
        }
    }
    var symbol: String {
        switch self {
        case .spring: "arrow.up.and.down.and.sparkles"
        case .smooth: "water.waves"
        case .fast: "bolt.fill"
        case .liquid: "drop.fill"
        case .elastic: "circle.dotted.and.circle"
        case .curtain: "curtains.open"
        }
    }
    var isPremium: Bool { self == .liquid || self == .elastic || self == .curtain }

    var animation: Animation {
        switch self {
        case .spring: .spring(response: 0.42, dampingFraction: 0.68)
        case .smooth: .smooth(duration: 0.36)
        case .fast: .snappy(duration: 0.2)
        case .liquid: .interpolatingSpring(stiffness: 210, damping: 17)
        case .elastic: .spring(response: 0.55, dampingFraction: 0.48)
        case .curtain: .spring(response: 0.5, dampingFraction: 0.82)
        }
    }

    enum Order { case together, widthFirst, heightFirst }
    var order: Order {
        switch self {
        case .liquid: .widthFirst
        case .curtain: .heightFirst
        default: .together
        }
    }
}

// MARK: Kaplama

enum Skin: String, CaseIterable, Identifiable {
    case black, graphite, midnight, leather, walnut, carbon, aluminum, marble, velvet, frost, aurora
    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: "Klasik siyah"
        case .graphite: "Grafit"
        case .midnight: "Gece mavisi"
        case .leather: "Deri"
        case .walnut: "Ceviz"
        case .carbon: "Karbon"
        case .aluminum: "Alüminyum"
        case .marble: "Mermer"
        case .velvet: "Kadife"
        case .frost: "Buzlu cam"
        case .aurora: "Aurora"
        }
    }

    var isPremium: Bool {
        switch self {
        case .black, .graphite, .midnight: false
        default: true
        }
    }

    /// Açık renkli kaplamalarda yazılar koyu olur.
    var isLight: Bool { self == .aluminum || self == .marble }

    var base: Color {
        switch self {
        case .black: .black
        case .graphite: Color(red: 0.17, green: 0.18, blue: 0.19)
        case .midnight: Color(red: 0.06, green: 0.12, blue: 0.24)
        case .leather: Color(red: 0.23, green: 0.14, blue: 0.09)
        case .walnut: Color(red: 0.29, green: 0.18, blue: 0.11)
        case .carbon: Color(white: 0.08)
        case .aluminum: Color(white: 0.79)
        case .marble: Color(red: 0.93, green: 0.92, blue: 0.90)
        case .velvet: Color(red: 0.33, green: 0.04, blue: 0.10)
        case .frost: Color(white: 0.1)
        case .aurora: Color(red: 0.02, green: 0.04, blue: 0.08)
        }
    }

    var hasStitch: Bool { self == .leather }
    /// Açılırken üzerinden ışık geçen cilalı yüzeyler.
    var isGlossy: Bool { [.walnut, .carbon, .aluminum, .marble, .frost, .velvet].contains(self) }
}

// MARK: Süsler

enum Accessory: String, CaseIterable, Identifiable {
    case none, lace, evilEye, icicles, lights, tassels, vine
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: "Yok"
        case .lace: "Dantel örtü"
        case .evilEye: "Nazar boncuğu"
        case .icicles: "Buz sarkıtı"
        case .lights: "Yılbaşı ışıkları"
        case .tassels: "Püskül"
        case .vine: "Çiçekli sarmaşık"
        }
    }
    var subtitle: String {
        switch self {
        case .none: "Sade"
        case .lace: "Dokununca kabarır, açılınca saçak olur"
        case .evilEye: "Dokununca sallanır"
        case .icicles: "Dokununca damla düşer, içeride kar"
        case .lights: "Açıkken yanıp söner, dokununca sallanır"
        case .tassels: "Kilim şerit, renkli püsküller"
        case .vine: "Yapraklar dokununca hışırdar"
        }
    }
    var isPremium: Bool { self != .none }
    /// Kenarın altına ne kadar sarktığı (fareyle dokunma alanı için).
    var hang: CGFloat {
        switch self {
        case .none: 0
        case .lace: 30
        case .evilEye: 46
        case .icicles: 22
        case .lights: 26
        case .tassels: 26
        case .vine: 30
        }
    }
}

/// Premium kilidi. Demo sürümde her şey açık; ileride satın alma ile bağlanacak.
enum PremiumGate {
    static let demoUnlockAll = true
    static func isUnlocked(_ skin: Skin) -> Bool { demoUnlockAll || !skin.isPremium }
    static func isUnlocked(_ a: NotchAnimation) -> Bool { demoUnlockAll || !a.isPremium }
    static func isUnlocked(_ a: Accessory) -> Bool { demoUnlockAll || !a.isPremium }
}

// MARK: Kaplama çizimi

struct SkinBackground: View {
    let skin: Skin
    /// Canlı kaplamalar (Aurora, Kadife) yalnızca bu true iken hareket eder; kapalıyken CPU harcamaz.
    var animated = false

    var body: some View {
        switch skin {
        case .aurora: AuroraSkin(animated: animated)
        case .velvet: VelvetSkin(animated: animated)
        case .frost: FrostSkin()
        default: StaticSkin(skin: skin)
        }
    }
}

private struct StaticSkin: View {
    let skin: Skin
    var body: some View {
        ZStack {
            skin.base
            switch skin {
            case .leather:
                TextureLayer(kind: .leather)
                RadialGradient(colors: [.white.opacity(0.07), .clear], center: .top, startRadius: 0, endRadius: 260)
            case .walnut:
                TextureLayer(kind: .walnut)
                LinearGradient(colors: [.white.opacity(0.12), .clear, .black.opacity(0.18)], startPoint: .top, endPoint: .bottom)
            case .carbon:
                TextureLayer(kind: .carbon)
                LinearGradient(colors: [.white.opacity(0.10), .clear, .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case .aluminum:
                TextureLayer(kind: .brushed)
                LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.08)], startPoint: .top, endPoint: .bottom)
            case .marble:
                TextureLayer(kind: .marble)
                LinearGradient(colors: [.white.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom)
            case .midnight:
                LinearGradient(colors: [.white.opacity(0.06), .clear], startPoint: .top, endPoint: .bottom)
            default: EmptyView()
            }
        }
    }
}

/// Yavaşça dalgalanan kuzey ışıkları.
private struct AuroraSkin: View {
    let animated: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { ctx in
            let t = Float(ctx.date.timeIntervalSinceReferenceDate)
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.45 + 0.2 * sin(t * 0.7)], [0.5 + 0.22 * sin(t * 0.45), 0.5 + 0.18 * cos(t * 0.6)], [1, 0.55 + 0.2 * cos(t * 0.8)],
                    [0, 1], [0.5, 1], [1, 1],
                ],
                colors: [
                    .black, Color(red: 0.02, green: 0.10, blue: 0.12), .black,
                    Color(red: 0.05, green: 0.62, blue: 0.45), Color(red: 0.32, green: 0.20, blue: 0.78), Color(red: 0.08, green: 0.45, blue: 0.72),
                    Color(red: 0.02, green: 0.05, blue: 0.10), Color(red: 0.06, green: 0.28, blue: 0.32), Color(red: 0.05, green: 0.03, blue: 0.10),
                ])
            .overlay(Color.black.opacity(0.25))
        }
    }
}

/// Işığı yavaşça kayan kadife.
private struct VelvetSkin: View {
    let animated: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                Skin.velvet.base
                RadialGradient(colors: [Color(red: 0.9, green: 0.4, blue: 0.5).opacity(0.28), .clear],
                               center: UnitPoint(x: 0.5 + 0.38 * sin(t * 0.35), y: 0.15 + 0.15 * cos(t * 0.27)),
                               startRadius: 0, endRadius: 260)
                TextureLayer(kind: .velvet)
                LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

/// Arkadaki masaüstünü bulanıklaştıran buzlu cam.
private struct FrostSkin: View {
    var body: some View {
        ZStack {
            BehindWindowBlur()
            Color.black.opacity(0.28)
            LinearGradient(colors: [.white.opacity(0.14), .clear, .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)
        }
    }
}

struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// MARK: Cila ve parlama

/// Kenarlara derinlik veren ince ışık ve gölge.
struct SkinFinish<S: InsettableShape>: View {
    let shape: S
    let skin: Skin
    var body: some View {
        if skin != .black {
            ZStack {
                shape.inset(by: 0.5)
                    .stroke(LinearGradient(colors: [.clear, .white.opacity(skin.isLight ? 0.5 : 0.10), .white.opacity(skin.isLight ? 0.7 : 0.22)],
                                           startPoint: .top, endPoint: .bottom), lineWidth: 1)
                shape.inset(by: 1.5)
                    .stroke(Color.black.opacity(skin.isLight ? 0.08 : 0.25), lineWidth: 1)
                    .blur(radius: 1.5)
            }
            .allowsHitTesting(false)
        }
    }
}

/// Açılışta yüzeyin üstünden geçen ışık bandı.
struct ShineSweep: View {
    let trigger: Bool
    var strength: Double = 0.3
    @State private var x: CGFloat = -1

    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [.clear, .white.opacity(strength), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: max(g.size.width * 0.28, 60), height: g.size.height * 1.8)
                .rotationEffect(.degrees(20))
                .offset(x: x * g.size.width, y: -g.size.height * 0.4)
                .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, on in
            guard on else { return }
            x = -0.4
            withAnimation(.easeInOut(duration: 1.1).delay(0.15)) { x = 1.3 }
        }
    }
}

// MARK: Dokular

struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: Doku önbelleği

/// Dokular her karede yeniden çizilirse çok kasar. Bu yüzden açılışta bir kez,
/// sabit ve yeterince büyük bir alana çizilip resim olarak saklanır.
enum TextureKind: CaseIterable {
    case leather, walnut, carbon, brushed, marble, velvet

    func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        switch self {
        case .leather: Texture.leather(ctx, size)
        case .walnut: Texture.walnut(ctx, size)
        case .carbon: Texture.carbon(ctx, size)
        case .brushed: Texture.brushed(ctx, size)
        case .marble: Texture.marble(ctx, size)
        case .velvet: Texture.velvetPile(ctx, size)
        }
    }
}

@MainActor
enum TextureCache {
    /// Panelin en büyük halinden biraz büyük.
    static let size = CGSize(width: 760, height: 440)
    private static var images: [TextureKind: CGImage] = [:]

    static func image(_ kind: TextureKind) -> CGImage? { images[kind] }

    static func prewarm() {
        for kind in TextureKind.allCases where images[kind] == nil {
            let view = Canvas { ctx, s in kind.draw(ctx, s) }.frame(width: size.width, height: size.height)
            let r = ImageRenderer(content: view)
            r.scale = 2
            images[kind] = r.cgImage
        }
    }
}

struct TextureLayer: View {
    let kind: TextureKind
    var body: some View {
        if let img = TextureCache.image(kind) {
            Image(decorative: img, scale: 2)
                .frame(width: TextureCache.size.width, height: TextureCache.size.height)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
                .clipped()
                .allowsHitTesting(false)
        }
    }
}

private enum Texture {
    static func valid(_ size: CGSize) -> Bool {
        size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0 && size.width < 5000 && size.height < 5000
    }

    static func leather(_ ctx: GraphicsContext, _ size: CGSize) {
        guard valid(size) else { return }
        var rng = SeededRNG(state: 7)
        let count = Int(size.width * size.height / 14)
        for _ in 0..<count {
            let x = CGFloat.random(in: 0...size.width, using: &rng)
            let y = CGFloat.random(in: 0...size.height, using: &rng)
            let r = CGFloat.random(in: 0.6...2.0, using: &rng)
            let dark = Bool.random(using: &rng)
            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r * 0.8)),
                     with: .color(dark ? .black.opacity(0.24) : Color(red: 0.62, green: 0.42, blue: 0.28).opacity(0.13)))
        }
    }

    static func walnut(_ ctx: GraphicsContext, _ size: CGSize) {
        guard valid(size) else { return }
        var rng = SeededRNG(state: 21)
        var y: CGFloat = -4
        while y < size.height + 6 {
            var p = Path()
            let amp = CGFloat.random(in: 0.5...2.6, using: &rng)
            let freq = CGFloat.random(in: 0.006...0.02, using: &rng)
            let phase = CGFloat.random(in: 0...6, using: &rng)
            p.move(to: CGPoint(x: 0, y: y))
            var x: CGFloat = 0
            while x <= size.width {
                p.addLine(to: CGPoint(x: x, y: y + sin(x * freq + phase) * amp))
                x += 6
            }
            let light = Bool.random(using: &rng)
            ctx.stroke(p, with: .color(light ? Color(red: 0.58, green: 0.38, blue: 0.22).opacity(0.28) : .black.opacity(0.26)),
                       lineWidth: CGFloat.random(in: 0.5...1.6, using: &rng))
            y += CGFloat.random(in: 2...5, using: &rng)
        }
        // Budak
        let knot = CGPoint(x: size.width * 0.78, y: size.height * 0.62)
        for k in 0..<5 {
            let r = CGFloat(4 + k * 4)
            ctx.stroke(Path(ellipseIn: CGRect(x: knot.x - r * 1.8, y: knot.y - r * 0.6, width: r * 3.6, height: r * 1.2)),
                       with: .color(.black.opacity(0.18 - Double(k) * 0.025)), lineWidth: 1)
        }
    }

    static func carbon(_ ctx: GraphicsContext, _ size: CGSize) {
        guard valid(size) else { return }
        let cell: CGFloat = 5
        var i = 0
        var y: CGFloat = 0
        while y < size.height {
            var j = 0
            var x: CGFloat = 0
            while x < size.width {
                let even = (i + j) % 2 == 0
                ctx.fill(Path(CGRect(x: x, y: y, width: cell, height: cell)), with: .color(Color(white: even ? 0.15 : 0.09)))
                let hl = even ? CGRect(x: x, y: y, width: cell, height: 1) : CGRect(x: x, y: y, width: 1, height: cell)
                ctx.fill(Path(hl), with: .color(.white.opacity(0.07)))
                x += cell; j += 1
            }
            y += cell; i += 1
        }
    }

    static func brushed(_ ctx: GraphicsContext, _ size: CGSize) {
        guard valid(size) else { return }
        var rng = SeededRNG(state: 3)
        var y: CGFloat = 0
        while y < size.height {
            let light = Bool.random(using: &rng)
            ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.6)),
                     with: .color(light ? .white.opacity(Double.random(in: 0.05...0.22, using: &rng))
                                        : .black.opacity(Double.random(in: 0.02...0.08, using: &rng))))
            y += CGFloat.random(in: 0.6...1.8, using: &rng)
        }
    }

    static func marble(_ ctx: GraphicsContext, _ size: CGSize) {
        guard valid(size) else { return }
        var rng = SeededRNG(state: 11)
        for k in 0..<10 {
            var p = Path()
            var pt = CGPoint(x: -10, y: CGFloat.random(in: -20...size.height, using: &rng))
            p.move(to: pt)
            while pt.x < size.width + 20 {
                let next = CGPoint(x: pt.x + CGFloat.random(in: 25...70, using: &rng),
                                   y: pt.y + CGFloat.random(in: -18...24, using: &rng))
                let c = CGPoint(x: (pt.x + next.x) / 2 + CGFloat.random(in: -15...15, using: &rng),
                                y: (pt.y + next.y) / 2 + CGFloat.random(in: -15...15, using: &rng))
                p.addQuadCurve(to: next, control: c)
                pt = next
            }
            let strong = k % 3 == 0
            let gold = k == 4
            ctx.stroke(p, with: .color(gold ? Color(red: 0.78, green: 0.62, blue: 0.32).opacity(0.55) : Color(white: 0.45).opacity(strong ? 0.32 : 0.14)),
                       lineWidth: strong || gold ? 1.2 : CGFloat.random(in: 0.4...0.9, using: &rng))
        }
    }

    static func velvetPile(_ ctx: GraphicsContext, _ size: CGSize) {
        guard valid(size) else { return }
        var rng = SeededRNG(state: 99)
        let count = Int(size.width * size.height / 22)
        for _ in 0..<count {
            let x = CGFloat.random(in: 0...size.width, using: &rng)
            let y = CGFloat.random(in: 0...size.height, using: &rng)
            ctx.fill(Path(CGRect(x: x, y: y, width: 0.8, height: 0.8)),
                     with: .color(Bool.random(using: &rng) ? .black.opacity(0.25) : .white.opacity(0.05)))
        }
    }
}
