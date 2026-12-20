import SwiftUI

// MARK: Dokunma dalgası

/// Fare süse değdiğinde ya da çentik açılıp kapandığında oluşan bir "dürtme".
struct Ripple: Equatable {
    let time: Date
    /// Çentik ortasına göre yatay konum (nokta).
    let x: CGFloat
    let power: CGFloat
}

/// Son dürtmeleri tutar; her süs parçası kendi konumundaki salınımı buradan okur.
/// Dalga dokunulan noktadan yanlara doğru yayılır, uzaklaştıkça ve zamanla söner.
struct RippleField: Equatable {
    private(set) var events: [Ripple] = []

    mutating func add(x: CGFloat, power: CGFloat, at time: Date = Date()) {
        events.append(Ripple(time: time, x: x, power: power))
        if events.count > 5 { events.removeFirst(events.count - 5) }
    }

    var lastTime: Date { events.last?.time ?? .distantPast }
    func isActive(_ t: Date) -> Bool { t.timeIntervalSince(lastTime) < 5.5 }

    /// Yaklaşık -1…1 arası salınım. İşaret, parçayı dokunulan yerden uzağa iter.
    func wave(x: CGFloat, t: Date, freq: Double = 7.2, damp: Double = 1.5, speed: Double = 520, reach: Double = 170) -> CGFloat {
        var v = 0.0
        for e in events {
            let dist = Double(abs(x - e.x))
            let dt = t.timeIntervalSince(e.time) - dist / speed
            guard dt > 0, dt < 6 else { continue }
            let side: Double = x >= e.x ? 1 : -1
            let falloff = 1 / (1 + dist / reach)
            v += side * Double(e.power) * falloff * exp(-dt * damp) * sin(dt * freq)
        }
        return CGFloat(max(-1.4, min(1.4, v)))
    }

    /// Dokunuştan hemen sonra yükselip yavaşça sönen 0…1 zarf (kabarma için).
    func swell(t: Date, damp: Double = 1.9) -> CGFloat {
        var v = 0.0
        for e in events {
            let dt = t.timeIntervalSince(e.time)
            guard dt > 0, dt < 6 else { continue }
            v += Double(e.power) * min(1, dt * 7) * exp(-dt * damp)
        }
        return CGFloat(min(1.2, v))
    }
}

/// Dokunuşların tutulduğu yer. Sadece süsler bunu izler.
final class AccessoryTouch: ObservableObject {
    static let shared = AccessoryTouch()
    @Published var field = RippleField()
}

/// Dokunuşları okuyan küçük sarmalayıcı: değişiklikte sadece içindeki süs yeniden çizilir.
struct TouchReader<Content: View>: View {
    @ObservedObject private var touch = AccessoryTouch.shared
    @ViewBuilder let content: (RippleField) -> Content
    var body: some View { content(touch.field) }
}

/// Süsleri sadece gerektiğinde canlandırır: dokunuştan sonra birkaç saniye ya da `always` açıkken.
/// Boştayken TimelineView durur, işlemci harcanmaz.
struct AccessoryClock<Content: View>: View {
    let field: RippleField
    var always = false
    var fps: Double = 60
    @ViewBuilder let content: (Date) -> Content
    @State private var running = false
    @State private var stopWork: DispatchWorkItem?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / (running ? 60 : fps), paused: !(running || always))) { tl in
            content(tl.date)
        }
        .onChange(of: field.lastTime) { _, _ in wake() }
        .onAppear { if field.isActive(Date()) { wake() } }
    }

    private func wake() {
        running = true
        stopWork?.cancel()
        let w = DispatchWorkItem { running = false }
        stopWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5, execute: w)
    }
}

// MARK: Çizim yardımcıları

private extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    func rotated(_ a: CGFloat, around c: CGPoint) -> CGPoint {
        let s = sin(a), co = cos(a)
        let dx = x - c.x, dy = y - c.y
        return CGPoint(x: c.x + dx * co - dy * s, y: c.y + dx * s + dy * co)
    }
}

private func quad(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    let u = 1 - t
    return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
}

private func polyline(_ pts: [CGPoint], closed: Bool = false) -> Path {
    var p = Path()
    guard let f = pts.first else { return p }
    p.move(to: f)
    for q in pts.dropFirst() { p.addLine(to: q) }
    if closed { p.closeSubpath() }
    return p
}

/// İplik püskülü: düğüm + yelpaze gibi açılan iplikler. `angle` radyan.
private func drawTassel(_ ctx: inout GraphicsContext, top: CGPoint, length: CGFloat, width: CGFloat, angle: CGFloat,
                        color: Color, knot: Color, strands: Int = 7) {
    let knotC = CGPoint(x: top.x, y: top.y + 2.2).rotated(angle, around: top)
    for i in 0..<strands {
        let f = CGFloat(i) / CGFloat(max(strands - 1, 1)) - 0.5
        let a = CGPoint(x: top.x + f * width * 0.35, y: top.y + 3.5)
        let b = CGPoint(x: top.x + f * width, y: top.y + length)
        let c = CGPoint(x: top.x + f * width * 0.5, y: top.y + length * 0.55)
        var p = Path()
        p.move(to: a.rotated(angle, around: top))
        p.addQuadCurve(to: b.rotated(angle * 1.25, around: top), control: c.rotated(angle * 1.1, around: top))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }
    // Uçlara doğru koyulaşan gölge ipliği
    var mid = Path()
    mid.move(to: CGPoint(x: top.x, y: top.y + 4).rotated(angle, around: top))
    mid.addLine(to: CGPoint(x: top.x, y: top.y + length - 1).rotated(angle * 1.2, around: top))
    ctx.stroke(mid, with: .color(.black.opacity(0.18)), lineWidth: 0.8)
    ctx.fill(Path(ellipseIn: CGRect(x: knotC.x - 2.3, y: knotC.y - 2, width: 4.6, height: 4)), with: .color(knot))
    ctx.fill(Path(ellipseIn: CGRect(x: knotC.x - 1.3, y: knotC.y - 1.5, width: 1.6, height: 1.2)), with: .color(.white.opacity(0.55)))
}

// MARK: Dantel örtü

/// Televizyon üstündeki tığ işi örtü. Kapalıyken ucunda püskül olan üçgen örtü,
/// açıkken saçak. Dokununca kumaş gibi kabarır ve dalgalanır.
struct LaceView: View, Animatable {
    var band: CGFloat
    var tip: CGFloat
    var field = RippleField()
    var date = Date.distantPast

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(band, tip) }
        set { band = newValue.first; tip = newValue.second }
    }

    static let thread = Color(red: 0.99, green: 0.97, blue: 0.92)

    /// Tek bir gül motifi (halka + ortada ve çevresinde boncuklar + hafif gölge), önceden çizilmiş.
    static let motif: CGImage = {
        let scale: CGFloat = 2, size: CGFloat = 14
        let px = Int(size * scale)
        let cg = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.scaleBy(x: scale, y: scale)
        let c = CGPoint(x: size / 2, y: size / 2)
        let thread = CGColor(srgbRed: 0.99, green: 0.97, blue: 0.92, alpha: 1)
        // CoreGraphics'te y yukarı doğru: gölge için 1 aşağı = -1
        cg.setStrokeColor(CGColor(gray: 0, alpha: 0.4))
        cg.setLineWidth(1.1)
        cg.strokeEllipse(in: CGRect(x: c.x - 3, y: c.y - 4, width: 6, height: 6))
        cg.setStrokeColor(thread)
        cg.setLineWidth(1.05)
        cg.strokeEllipse(in: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6))
        cg.setFillColor(thread)
        cg.fillEllipse(in: CGRect(x: c.x - 0.9, y: c.y - 0.9, width: 1.8, height: 1.8))
        for k in 0..<6 {
            let a = CGFloat(k) * .pi / 3 + .pi / 6
            cg.fillEllipse(in: CGRect(x: c.x + cos(a) * 4.6 - 0.75, y: c.y + sin(a) * 4.6 - 0.75, width: 1.5, height: 1.5))
        }
        return cg.makeImage()!
    }()
    static let threadShade = Color(red: 0.86, green: 0.80, blue: 0.70)
    private let margin: CGFloat = 16
    private let bottomMargin: CGFloat = 26

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, _ in draw(&ctx, size: geo.size) }
                .frame(width: geo.size.width + margin * 2, height: geo.size.height + bottomMargin)
                .offset(x: -margin)
        }
        .allowsHitTesting(false)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize) {
        guard size.width > 2, size.height > 2, size.width.isFinite, size.height.isFinite else { return }
        ctx.translateBy(x: margin, y: 0)
        let w = size.width, h = size.height
        let cx = w / 2
        let b = min(band, h), t = max(0, min(tip, h - b))
        let open = min(1, band / 9)
        let active = field.isActive(date)
        let swell = active ? field.swell(t: date) : 0

        // Kumaş deformasyonu: aşağı sarkan kısımlar daha çok hareket eder.
        func warp(_ p: CGPoint) -> CGPoint {
            guard active else { return p }
            let depth = pow(max(0, p.y) / max(h, 1), 1.25)
            let wv = field.wave(x: p.x - cx, t: date, freq: 6.2, damp: 1.6, speed: 380)
            let spread = (p.x - cx) * swell * 0.07 * depth
            return CGPoint(x: p.x + wv * 4.2 * depth + spread,
                           y: p.y + depth * (swell * (6 - open * 3.5) + abs(wv) * 1.6))
        }

        // Dış hat: fistolu kenar noktaları ve tepe noktaları (pikoteler için)
        var outline: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0), CGPoint(x: w, y: b)]
        var peaks: [CGPoint] = []
        let scallop: CGFloat = 3.8
        func scallops(_ a: CGPoint, _ z: CGPoint) {
            let dx = z.x - a.x, dy = z.y - a.y
            let len = max(hypot(dx, dy), 0.001)
            let n = max(1, Int(len / (scallop * 2)))
            let nx = dy / len, ny = -dx / len
            for i in 0..<n {
                let s = CGFloat(i) / CGFloat(n), e = CGFloat(i + 1) / CGFloat(n)
                let st = CGPoint(x: a.x + dx * s, y: a.y + dy * s)
                let en = CGPoint(x: a.x + dx * e, y: a.y + dy * e)
                let mid = CGPoint(x: (st.x + en.x) / 2, y: (st.y + en.y) / 2)
                let c = CGPoint(x: mid.x + nx * scallop * 1.8, y: mid.y + ny * scallop * 1.8)
                for k in 1...4 { outline.append(quad(st, c, en, CGFloat(k) / 4)) }
                peaks.append(CGPoint(x: mid.x + nx * scallop * 1.25, y: mid.y + ny * scallop * 1.25))
            }
        }
        let tipPt = CGPoint(x: cx, y: b + t)
        scallops(CGPoint(x: w, y: b), tipPt)
        scallops(tipPt, CGPoint(x: 0, y: b))
        let shape = polyline(outline.map(warp), closed: true)

        let thread = GraphicsContext.Shading.color(Self.thread)
        // Kumaşın kendisi: hafif krem gövde, dantel delikleri arasından çentik görünür
        ctx.fill(shape, with: .color(Self.thread.opacity(0.10)))

        var inner = ctx
        inner.clip(to: shape)

        // Ortadaki gül madalyonu (sadece üçgen örtüdeyken)
        let medR = min(t * 0.3, 12) * (1 - open)
        let medC = CGPoint(x: cx, y: b + t * 0.36)
        if medR > 3 {
            let c = warp(medC)
            for k in 0..<10 {
                let a = CGFloat(k) / 10 * .pi * 2
                let pc = CGPoint(x: c.x + cos(a) * medR * 0.62, y: c.y + sin(a) * medR * 0.62)
                var petal = Path(ellipseIn: CGRect(x: -medR * 0.32, y: -medR * 0.17, width: medR * 0.64, height: medR * 0.34))
                petal = petal.applying(CGAffineTransform(rotationAngle: a)).applying(CGAffineTransform(translationX: pc.x, y: pc.y))
                inner.stroke(petal, with: thread, lineWidth: 0.9)
            }
            inner.stroke(Path(ellipseIn: CGRect(x: c.x - medR, y: c.y - medR, width: medR * 2, height: medR * 2)), with: thread, lineWidth: 0.8)
            inner.stroke(Path(ellipseIn: CGRect(x: c.x - medR * 0.32, y: c.y - medR * 0.32, width: medR * 0.64, height: medR * 0.64)), with: thread, lineWidth: 1.2)
            inner.fill(Path(ellipseIn: CGRect(x: c.x - 1.3, y: c.y - 1.3, width: 2.6, height: 2.6)), with: thread)
        }

        // Petek düzeninde küçük güller ve onları bağlayan iplikler.
        // Hepsi üç büyük yola toplanır ve tek seferde çizilir (yüzlerce ayrı çizim yerine).
        let s: CGFloat = 10.5, rowH = s * 0.87
        let rows = Int((h + s) / rowH) + 1
        let cols = Int((w + 2 * s) / s) + 2
        func node(_ r: Int, _ c: Int) -> CGPoint {
            CGPoint(x: -s + (r % 2 == 0 ? 0 : s / 2) + CGFloat(c) * s, y: 5.5 + CGFloat(r) * rowH)
        }
        var offs = [[CGPoint]](repeating: [CGPoint](repeating: .zero, count: cols), count: rows)
        if active {
            for r in 0..<rows { for c in 0..<cols {
                let p = node(r, c), q = warp(p)
                offs[r][c] = CGPoint(x: q.x - p.x, y: q.y - p.y)
            } }
        }
        func skip(_ p: CGPoint) -> Bool { medR > 3 && hypot(p.x - medC.x, p.y - medC.y) < medR + 3.5 }
        var links = Path()
        var spots: [CGPoint] = []
        spots.reserveCapacity(rows * cols)
        for r in 0..<rows {
            for c in 0..<cols {
                let p0 = node(r, c)
                guard !skip(p0) else { continue }
                let o = offs[r][c]
                let p = CGPoint(x: p0.x + o.x, y: p0.y + o.y)
                spots.append(p)
                // Komşulara iplik: sağ, sağ-alt, sol-alt
                let even = r % 2 == 0
                let nbrs = [(r, c + 1), (r + 1, even ? c : c + 1), (r + 1, even ? c - 1 : c)]
                for (nr, nc) in nbrs where nr < rows && nc >= 0 && nc < cols {
                    let q0 = node(nr, nc)
                    guard !skip(q0) else { continue }
                    let qo = offs[nr][nc]
                    let q = CGPoint(x: q0.x + qo.x, y: q0.y + qo.y)
                    let dx = q.x - p.x, dy = q.y - p.y, len = max(hypot(dx, dy), 0.01)
                    links.move(to: CGPoint(x: p.x + dx / len * 3, y: p.y + dy / len * 3))
                    links.addLine(to: CGPoint(x: q.x - dx / len * 3, y: q.y - dy / len * 3))
                }
            }
        }
        // Gölge yerine iplikleri bir piksel aşağıda koyu çizmek (bulanık gölgeden çok daha ucuz)
        var shadowCtx = inner
        shadowCtx.translateBy(x: 0, y: 1)
        shadowCtx.stroke(links, with: .color(.black.opacity(0.35)), lineWidth: 0.7)
        inner.stroke(links, with: thread, lineWidth: 0.6)
        // Gül motifi bir kere resim olarak hazırlanır, her düğüme damga gibi basılır
        let motif = inner.resolve(Image(decorative: Self.motif, scale: 2))
        for p in spots { inner.draw(motif, at: p, anchor: .center) }


        // Kenar: kalın zincir + tığ dokusu veren kesikli iplik + pikoteler
        var edgeShadow = ctx
        edgeShadow.translateBy(x: 0, y: 1.2)
        edgeShadow.stroke(shape, with: .color(.black.opacity(0.45)), lineWidth: 2.8)
        ctx.stroke(shape, with: thread, lineWidth: 2.6)
        ctx.stroke(shape, with: .color(Self.threadShade), style: StrokeStyle(lineWidth: 0.9, dash: [1.4, 1.6]))
        var picots = Path()
        for pk in peaks {
            let q = warp(pk)
            picots.addEllipse(in: CGRect(x: q.x - 1.4, y: q.y - 1.4, width: 2.8, height: 2.8))
        }
        ctx.stroke(picots, with: thread, lineWidth: 0.9)
        var top = Path()
        top.move(to: CGPoint(x: 0, y: 1.5)); top.addLine(to: CGPoint(x: w, y: 1.5))
        ctx.stroke(top, with: thread, lineWidth: 3)
        ctx.stroke(top, with: .color(Self.threadShade), style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))

        // Püsküller: kapalıyken ucunda bir tane, açıkken saçak boyunca küçükler
        let tassel = Self.thread
        if open < 0.99 {
            var tc = ctx
            tc.opacity = 1 - open
            let ang = active ? field.wave(x: 0, t: date, freq: 6.5, damp: 1.3) * 0.55 : 0
            drawTassel(&tc, top: warp(tipPt) + CGPoint(x: 0, y: 2), length: 15, width: 7, angle: ang,
                       color: tassel, knot: Color(red: 0.93, green: 0.86, blue: 0.7))
        }
        if open > 0.01 {
            var tc = ctx
            tc.opacity = open
            let n = max(2, Int(w / 64))
            for i in 0..<n {
                let fx = (CGFloat(i) + 0.5) / CGFloat(n) * w
                let fy = b + t * (1 - abs(fx - cx) / (w / 2)) + 2.5
                let ang = active ? field.wave(x: fx - cx, t: date, freq: 7, damp: 1.4) * 0.6 : 0
                drawTassel(&tc, top: warp(CGPoint(x: fx, y: fy)), length: 9, width: 5, angle: ang,
                           color: tassel, knot: Color(red: 0.93, green: 0.86, blue: 0.7), strands: 5)
            }
        }
    }
}

// MARK: Nazar boncuğu

/// Cam nazar boncuğu: katmanlı renkler, cam parlaması ve alttan yansıma.
struct EvilEyeBead: View {
    var size: CGFloat = 18
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color(red: 0.14, green: 0.42, blue: 0.95), Color(red: 0.03, green: 0.15, blue: 0.55),
                                                  Color(red: 0.01, green: 0.07, blue: 0.3)],
                                         center: UnitPoint(x: 0.38, y: 0.32), startRadius: 0, endRadius: size * 0.72))
            Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6)
            Circle().fill(RadialGradient(colors: [.white, Color(red: 0.9, green: 0.93, blue: 0.97)],
                                         center: .center, startRadius: size * 0.1, endRadius: size * 0.32))
                .frame(width: size * 0.6)
                .shadow(color: .black.opacity(0.35), radius: 0.6)
            Circle().fill(RadialGradient(colors: [Color(red: 0.6, green: 0.86, blue: 1), Color(red: 0.2, green: 0.55, blue: 0.95)],
                                         center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: size * 0.22))
                .frame(width: size * 0.4)
            Circle().fill(Color(red: 0.02, green: 0.04, blue: 0.12)).frame(width: size * 0.2)
            // Cam parlaması
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.55, height: size * 0.32)
                .offset(y: -size * 0.27)
            Circle().fill(Color.white).frame(width: size * 0.11).offset(x: -size * 0.2, y: -size * 0.2)
            // Alttan yansıyan ışık
            Circle().trim(from: 0.1, to: 0.4)
                .stroke(Color(red: 0.55, green: 0.8, blue: 1).opacity(0.55), style: StrokeStyle(lineWidth: size * 0.06, lineCap: .round))
                .frame(width: size * 0.84)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.5), radius: 2, y: 1.5)
    }
}

/// Kırmızı-altın burgulu kordon.
private struct TwistedCord: View {
    let length: CGFloat
    var body: some View {
        Canvas { ctx, size in
            let red = Color(red: 0.78, green: 0.12, blue: 0.14), gold = Color(red: 0.95, green: 0.78, blue: 0.4)
            for (i, color) in [red, gold].enumerated() {
                var p = Path()
                var y: CGFloat = 0
                p.move(to: CGPoint(x: size.width / 2, y: 0))
                while y <= size.height {
                    let x = size.width / 2 + sin(y * 1.3 + CGFloat(i) * .pi) * 0.9
                    p.addLine(to: CGPoint(x: x, y: y))
                    y += 0.5
                }
                ctx.stroke(p, with: .color(color), lineWidth: 1.05)
            }
        }
        .frame(width: 4, height: length)
    }
}

/// İpe asılı nazar boncuğu. Dokununca ya da çentik açılıp kapanınca sallanır;
/// boncuk ipten biraz gecikmeli hareket ettiği için gerçek bir sarkaç gibi görünür.
struct EvilEyeCharm: View {
    var field = RippleField()
    var stringLength: CGFloat = 12

    static func height(stringLength: CGFloat = 12) -> CGFloat { stringLength + 4 + 18 + 5 }

    var body: some View {
        AccessoryClock(field: field) { date in
            let a = field.wave(x: 0, t: date, freq: 6.8, damp: 1.25) * 24
            let lag = field.wave(x: 0, t: date.addingTimeInterval(-0.09), freq: 6.8, damp: 1.25) * 24
            VStack(spacing: 0) {
                TwistedCord(length: stringLength)
                // Altın başlık
                ZStack {
                    Capsule().fill(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.55), Color(red: 0.7, green: 0.5, blue: 0.18)],
                                                  startPoint: .top, endPoint: .bottom))
                        .frame(width: 6, height: 4)
                    Capsule().fill(Color.white.opacity(0.6)).frame(width: 2.5, height: 1).offset(x: -0.8, y: -0.8)
                }
                VStack(spacing: 0) {
                    EvilEyeBead(size: 18)
                    Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.9, blue: 0.6), Color(red: 0.7, green: 0.5, blue: 0.2)],
                                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 3))
                        .frame(width: 4.5, height: 4.5)
                        .offset(y: -0.5)
                }
                .rotationEffect(.degrees(lag - a), anchor: .top)
            }
            .rotationEffect(.degrees(a), anchor: .top)
        }
        .frame(width: 40, height: Self.height(stringLength: stringLength), alignment: .top)
        .allowsHitTesting(false)
    }
}

// MARK: Buz sarkıtı ve kar

/// Saydam buz sarkıtları ve üstünde kar. Dokununca en yakın sarkıttan damla düşer, buz parıldar.
struct IcicleRow: View {
    let long: Bool
    var field = RippleField()
    static let height: CGFloat = 20
    private let dropRoom: CGFloat = 34

    private struct Spike { let x, w, len: CGFloat }

    private func spikes(width: CGFloat) -> [Spike] {
        var rng = SeededRNG(state: 42)
        var out: [Spike] = []
        var x: CGFloat = 3
        while x < width - 3 {
            let w = CGFloat.random(in: 3.6...6.2, using: &rng)
            let len = CGFloat.random(in: 4...(long ? 17 : 13), using: &rng)
            out.append(Spike(x: x, w: w, len: len))
            x += CGFloat.random(in: 5...9, using: &rng)
        }
        return out
    }

    var body: some View {
        AccessoryClock(field: field) { date in
            Canvas { ctx, size in
                guard size.width > 6, size.width.isFinite else { return }
                let active = field.isActive(date)
                let list = spikes(width: size.width)
                let cx = size.width / 2
                let ice = Color(red: 0.74, green: 0.89, blue: 1)
                for (i, s) in list.enumerated() {
                    let sway = active ? field.wave(x: s.x - cx, t: date, freq: 11, damp: 2.6) * 1.1 : 0
                    let tipX = s.x + sway
                    var p = Path()
                    p.move(to: CGPoint(x: s.x - s.w / 2, y: 2))
                    p.addQuadCurve(to: CGPoint(x: tipX, y: 2 + s.len), control: CGPoint(x: s.x - s.w * 0.12, y: 2 + s.len * 0.6))
                    p.addQuadCurve(to: CGPoint(x: s.x + s.w / 2, y: 2), control: CGPoint(x: s.x + s.w * 0.12, y: 2 + s.len * 0.6))
                    p.closeSubpath()
                    ctx.fill(p, with: .linearGradient(Gradient(colors: [.white.opacity(0.92), ice.opacity(0.7), ice.opacity(0.18)]),
                                                      startPoint: CGPoint(x: s.x, y: 2), endPoint: CGPoint(x: s.x, y: 2 + s.len)))
                    ctx.stroke(p, with: .color(.white.opacity(0.35)), lineWidth: 0.4)
                    var hl = Path()
                    hl.move(to: CGPoint(x: s.x - s.w * 0.18, y: 3))
                    hl.addQuadCurve(to: CGPoint(x: tipX - 0.2, y: 2 + s.len * 0.8), control: CGPoint(x: s.x - s.w * 0.12, y: 2 + s.len * 0.4))
                    ctx.stroke(hl, with: .color(.white.opacity(0.95)), lineWidth: 0.6)
                    // Uçta asılı küçük su damlası
                    if i % 3 == 0 {
                        ctx.fill(Path(ellipseIn: CGRect(x: tipX - 0.9, y: 2 + s.len - 0.6, width: 1.8, height: 2.2)), with: .color(ice.opacity(0.85)))
                    }
                    // Dokununca parıltı
                    if active {
                        let g = max(0, field.wave(x: s.x - cx, t: date, freq: 9, damp: 1.8))
                        if g > 0.35 {
                            let c = CGPoint(x: s.x - s.w * 0.1, y: 2 + s.len * 0.35)
                            let r = 1.2 + g * 2.2
                            var star = Path()
                            star.move(to: CGPoint(x: c.x - r, y: c.y)); star.addLine(to: CGPoint(x: c.x + r, y: c.y))
                            star.move(to: CGPoint(x: c.x, y: c.y - r)); star.addLine(to: CGPoint(x: c.x, y: c.y + r))
                            ctx.stroke(star, with: .color(.white.opacity(Double(g))), lineWidth: 0.7)
                        }
                    }
                }
                // Düşen damlalar
                for e in field.events {
                    let dt = date.timeIntervalSince(e.time) - 0.12
                    guard dt > 0, dt < 1.1, let s = list.min(by: { abs($0.x - cx - e.x) < abs($1.x - cx - e.x) }) else { continue }
                    let y = 2 + s.len + 0.5 * 300 * CGFloat(dt * dt)
                    guard y < size.height else { continue }
                    let alpha = 1 - dt / 1.1
                    let drop = Path(ellipseIn: CGRect(x: s.x - 1.1, y: y - 1.6, width: 2.2, height: 3.2 + CGFloat(dt) * 2))
                    ctx.fill(drop, with: .color(ice.opacity(alpha)))
                    ctx.fill(Path(ellipseIn: CGRect(x: s.x - 0.6, y: y - 1.1, width: 0.8, height: 1)), with: .color(.white.opacity(alpha)))
                }
                // Kenardaki kar: kalın, yumuşak, ışıltılı
                var snow = Path()
                snow.move(to: CGPoint(x: 0, y: 0))
                var sx: CGFloat = 0
                var srng = SeededRNG(state: 8)
                while sx < size.width {
                    let nx = min(sx + CGFloat.random(in: 8...16, using: &srng), size.width)
                    snow.addQuadCurve(to: CGPoint(x: nx, y: 2.4), control: CGPoint(x: (sx + nx) / 2, y: CGFloat.random(in: 4...5.6, using: &srng)))
                    sx = nx
                }
                snow.addLine(to: CGPoint(x: size.width, y: 0))
                snow.closeSubpath()
                ctx.fill(snow, with: .linearGradient(Gradient(colors: [.white, Color(red: 0.86, green: 0.93, blue: 1)]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: 5)))
                var grng = SeededRNG(state: 77)
                for _ in 0..<Int(size.width / 14) {
                    let gx = CGFloat.random(in: 2...(size.width - 2), using: &grng)
                    ctx.fill(Path(ellipseIn: CGRect(x: gx, y: CGFloat.random(in: 0.5...2.5, using: &grng), width: 0.9, height: 0.9)),
                             with: .color(Color(red: 0.7, green: 0.88, blue: 1)))
                }
            }
            .frame(height: Self.height + dropRoom)
        }
        .frame(height: Self.height + dropRoom, alignment: .top)
        .padding(.bottom, -dropRoom)
        .shadow(color: Color(red: 0.6, green: 0.85, blue: 1).opacity(0.45), radius: 2)
        .allowsHitTesting(false)
    }
}

struct Snowfall: View {
    var count = 60
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                var rng = SeededRNG(state: 5)
                for _ in 0..<count {
                    let sx = Double.random(in: 0...1, using: &rng)
                    let sy = Double.random(in: 0...1, using: &rng)
                    let speed = Double.random(in: 10...28, using: &rng)
                    let r = Double.random(in: 0.7...2.1, using: &rng)
                    let h = size.height + 10
                    let y = (sy * h + t * speed).truncatingRemainder(dividingBy: h) - 5
                    let x = sx * size.width + sin(t * 0.8 + sx * 20) * 10
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                             with: .color(.white.opacity(0.12 + r * 0.1)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: Yılbaşı ışıkları

/// Kenardan sarkan kablo ve renkli ampuller. Açıkken yavaşça yanıp söner,
/// dokununca ampuller sallanır ve dokunulan yerden yanlara bir parlama dalgası geçer.
struct StringLights: View {
    var field = RippleField()
    var twinkle = false
    var sag: CGFloat = 9
    static let height: CGFloat = 26

    static let colors: [Color] = [
        Color(red: 1, green: 0.27, blue: 0.27), Color(red: 1, green: 0.76, blue: 0.2), Color(red: 0.3, green: 0.9, blue: 0.45),
        Color(red: 0.3, green: 0.62, blue: 1), Color(red: 1, green: 0.45, blue: 0.8),
    ]

    var body: some View {
        AccessoryClock(field: field, always: twinkle, fps: 12) { date in
            Canvas { ctx, size in draw(&ctx, size: size, date: date) }
        }
        .frame(height: Self.height)
        .allowsHitTesting(false)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, date: Date) {
        guard size.width > 20, size.width.isFinite else { return }
        let active = field.isActive(date)
        let w = size.width, cx = w / 2
        let swags = max(2, Int((w / 105).rounded()))
        let seg = w / CGFloat(swags)
        let t = date.timeIntervalSinceReferenceDate
        var bulbIndex = 0
        var bulbs: [(CGPoint, CGFloat, Color, Double)] = []
        var wire = Path()
        for sIdx in 0..<swags {
            let x0 = CGFloat(sIdx) * seg, x1 = x0 + seg
            let mx = (x0 + x1) / 2
            let sway = active ? field.wave(x: mx - cx, t: date, freq: 5.5, damp: 1.4) : 0
            let depth = sag + abs(sway) * 2
            let a = CGPoint(x: x0, y: 2), b = CGPoint(x: x1, y: 2)
            let c = CGPoint(x: mx + sway * 6, y: 2 + depth * 2)
            if sIdx == 0 { wire.move(to: a) }
            wire.addQuadCurve(to: b, control: c)
            let per = seg > 90 ? 4 : 3
            for k in 0..<per {
                let u = (CGFloat(k) + 0.5) / CGFloat(per)
                let p = quad(a, c, b, u)
                let d = CGPoint(x: 2 * (1 - u) * (c.x - a.x) + 2 * u * (b.x - c.x), y: 2 * (1 - u) * (c.y - a.y) + 2 * u * (b.y - c.y))
                let slope = atan2(d.y, d.x) * 0.35
                let swing = active ? field.wave(x: p.x - cx, t: date, freq: 7.5, damp: 1.5) * 0.5 : 0
                let color = Self.colors[bulbIndex % Self.colors.count]
                var glow = 0.82 + 0.18 * sin(Double(bulbIndex) * 2.3)
                if twinkle { glow = 0.62 + 0.38 * (0.5 + 0.5 * sin(t * 1.9 + Double(bulbIndex) * 1.7)) }
                if active { glow += Double(abs(field.wave(x: p.x - cx, t: date, freq: 9, damp: 1.6))) * 0.6 }
                bulbs.append((p, slope + swing, color, min(1.3, glow)))
                bulbIndex += 1
            }
        }
        ctx.stroke(wire, with: .color(Color(red: 0.1, green: 0.22, blue: 0.12)), lineWidth: 1.3)
        ctx.stroke(wire, with: .color(.white.opacity(0.12)), lineWidth: 0.4)

        for (p, angle, color, glow) in bulbs {
            var g = ctx
            g.translateBy(x: p.x, y: p.y)
            g.rotate(by: .radians(Double(angle)))
            // Işık halesi
            let r: CGFloat = 8.5
            g.fill(Path(ellipseIn: CGRect(x: -r, y: 2, width: r * 2, height: r * 2)),
                   with: .radialGradient(Gradient(colors: [color.opacity(0.55 * glow), color.opacity(0)]),
                                         center: CGPoint(x: 0, y: 2 + r), startRadius: 0, endRadius: r))
            // Duy
            g.fill(Path(roundedRect: CGRect(x: -1.7, y: 0, width: 3.4, height: 3.4), cornerRadius: 0.8),
                   with: .color(Color(red: 0.12, green: 0.28, blue: 0.14)))
            // Ampul
            let bulb = Path(ellipseIn: CGRect(x: -2.6, y: 3, width: 5.2, height: 7.6))
            g.fill(bulb, with: .linearGradient(Gradient(colors: [color.opacity(0.75 + 0.25 * min(1, glow)), color.opacity(0.55)]),
                                               startPoint: CGPoint(x: 0, y: 3), endPoint: CGPoint(x: 0, y: 10.6)))
            g.fill(Path(ellipseIn: CGRect(x: -1.4, y: 4.4, width: 1.4, height: 3)), with: .color(.white.opacity(0.65 * min(1, glow))))
        }
    }
}

// MARK: Püskül saçak

/// Kilim desenli dokuma şerit ve altında renkli Anadolu püskülleri.
struct TasselFringe: View {
    var field = RippleField()
    static let height: CGFloat = 26

    static let palette: [Color] = [
        Color(red: 0.74, green: 0.12, blue: 0.16), Color(red: 0.89, green: 0.64, blue: 0.16),
        Color(red: 0.13, green: 0.22, blue: 0.5), Color(red: 0.08, green: 0.47, blue: 0.45), Color(red: 0.95, green: 0.9, blue: 0.8),
    ]

    var body: some View {
        AccessoryClock(field: field) { date in
            Canvas { ctx, size in
                guard size.width > 10, size.width.isFinite else { return }
                let active = field.isActive(date)
                let w = size.width, cx = w / 2
                // Dokuma şerit
                let band = CGRect(x: 0, y: 0, width: w, height: 5.5)
                ctx.fill(Path(roundedRect: band, cornerRadius: 1.5), with: .color(Color(red: 0.55, green: 0.08, blue: 0.1)))
                var x: CGFloat = 3
                var k = 0
                while x < w - 2 {
                    var d = Path()
                    d.move(to: CGPoint(x: x, y: 0.8)); d.addLine(to: CGPoint(x: x + 2.4, y: 2.75))
                    d.addLine(to: CGPoint(x: x, y: 4.7)); d.addLine(to: CGPoint(x: x - 2.4, y: 2.75)); d.closeSubpath()
                    ctx.fill(d, with: .color(k % 2 == 0 ? Color(red: 0.95, green: 0.78, blue: 0.35) : Color(red: 0.95, green: 0.9, blue: 0.8)))
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 0.6, y: 2.15, width: 1.2, height: 1.2)), with: .color(Color(red: 0.13, green: 0.22, blue: 0.5)))
                    x += 6
                    k += 1
                }
                var edge = Path()
                edge.move(to: CGPoint(x: 0, y: 5.5)); edge.addLine(to: CGPoint(x: w, y: 5.5))
                ctx.stroke(edge, with: .color(Color(red: 0.95, green: 0.78, blue: 0.35)), style: StrokeStyle(lineWidth: 0.8, dash: [1.5, 1]))
                // Püsküller
                let gap: CGFloat = 13
                let n = max(2, Int(w / gap))
                let step = w / CGFloat(n)
                for i in 0..<n {
                    let px = (CGFloat(i) + 0.5) * step
                    let ang = active ? field.wave(x: px - cx, t: date, freq: 7, damp: 1.4) * 0.5 : 0
                    let color = Self.palette[i % Self.palette.count]
                    let len: CGFloat = i % 2 == 0 ? 16 : 12.5
                    var cord = Path()
                    cord.move(to: CGPoint(x: px, y: 5.5))
                    cord.addLine(to: CGPoint(x: px, y: 8).rotated(ang, around: CGPoint(x: px, y: 5.5)))
                    ctx.stroke(cord, with: .color(Color(red: 0.95, green: 0.78, blue: 0.35)), lineWidth: 0.9)
                    drawTassel(&ctx, top: CGPoint(x: px, y: 7.5).rotated(ang, around: CGPoint(x: px, y: 5.5)), length: len - 4, width: 5.2,
                               angle: ang, color: color, knot: Color(red: 0.95, green: 0.78, blue: 0.35), strands: 6)
                }
            }
        }
        .frame(height: Self.height)
        .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
        .allowsHitTesting(false)
    }
}

// MARK: Çiçekli sarmaşık

/// Kenar boyunca uzanan sarmaşık: yapraklar, küçük çiçekler ve iki yandan sarkan filizler.
/// Dokununca yapraklar hışırdar, filizler sallanır.
struct FlowerVine: View {
    var field = RippleField()
    var hang: CGFloat = 18
    private let side: CGFloat = 10
    static let height: CGFloat = 34

    var body: some View {
        AccessoryClock(field: field) { date in
            Canvas { ctx, size in
                guard size.width > 2 * side + 10, size.width.isFinite else { return }
                let active = field.isActive(date)
                let w = size.width - 2 * side, cx = size.width / 2
                ctx.translateBy(x: side, y: 0)
                let dark = Color(red: 0.13, green: 0.42, blue: 0.2), light = Color(red: 0.36, green: 0.7, blue: 0.3)
                func stemY(_ x: CGFloat) -> CGFloat { 3.2 + sin(x / 21) * 1.5 }
                func wv(_ x: CGFloat, _ f: Double = 8) -> CGFloat { active ? field.wave(x: x - (cx - side), t: date, freq: f, damp: 1.7) : 0 }

                // Gövde
                var stem = Path()
                stem.move(to: CGPoint(x: 0, y: stemY(0)))
                var x: CGFloat = 0
                while x <= w { stem.addLine(to: CGPoint(x: x, y: stemY(x))); x += 2 }
                ctx.stroke(stem, with: .color(Color(red: 0.25, green: 0.33, blue: 0.16)), lineWidth: 1.3)

                // Sarkan filizler (iki uçta)
                for (end, dir) in [(CGFloat(0), CGFloat(-1)), (w, CGFloat(1))] {
                    let sway = wv(end, 5.5) * 0.45
                    let top = CGPoint(x: end, y: stemY(end))
                    var pts: [CGPoint] = []
                    for k in 0...12 {
                        let u = CGFloat(k) / 12
                        let p = CGPoint(x: end + dir * (3 + sin(u * 3) * 2.5), y: top.y + u * hang)
                        pts.append(p.rotated(sway * u, around: top))
                    }
                    ctx.stroke(polyline(pts), with: .color(Color(red: 0.25, green: 0.33, blue: 0.16)), lineWidth: 1)
                    for (j, u) in [0.35, 0.62, 0.9].enumerated() {
                        let p = pts[Int(u * 12)]
                        leaf(&ctx, at: p, size: 4.2 - CGFloat(j) * 0.5, angle: (j % 2 == 0 ? 0.9 : -0.9) * dir + sway, dark: dark, light: light)
                    }
                }
                // Yapraklar
                var i = 0
                x = 5
                while x < w - 3 {
                    let up = i % 2 == 0
                    let base = up ? -0.75 : 0.85
                    let size = 4.6 + CGFloat((i * 37) % 5) * 0.35
                    leaf(&ctx, at: CGPoint(x: x, y: stemY(x)), size: size, angle: base + wv(x) * 0.55, dark: dark, light: light)
                    x += 8.5
                    i += 1
                }
                // Çiçekler
                let petals: [Color] = [Color(red: 1, green: 0.72, blue: 0.82), .white, Color(red: 0.98, green: 0.82, blue: 0.9)]
                var f = 0
                x = 16
                while x < w - 8 {
                    let bob = wv(x, 6) * 1.6
                    let c = CGPoint(x: x, y: stemY(x) + 1.5 + bob)
                    let r: CGFloat = f % 2 == 0 ? 3.3 : 2.7
                    for p in 0..<5 {
                        let a = CGFloat(p) / 5 * .pi * 2 + CGFloat(f) + wv(x, 6) * 0.3
                        let pc = CGPoint(x: c.x + cos(a) * r * 0.62, y: c.y + sin(a) * r * 0.62)
                        ctx.fill(Path(ellipseIn: CGRect(x: pc.x - r * 0.48, y: pc.y - r * 0.48, width: r * 0.96, height: r * 0.96)),
                                 with: .color(petals[f % petals.count]))
                    }
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.32, y: c.y - r * 0.32, width: r * 0.64, height: r * 0.64)),
                             with: .color(Color(red: 1, green: 0.82, blue: 0.25)))
                    x += 37
                    f += 1
                }
            }
        }
        .frame(height: Self.height)
        .padding(.horizontal, -side)
        .shadow(color: .black.opacity(0.45), radius: 1, y: 1)
        .allowsHitTesting(false)
    }

    private func leaf(_ ctx: inout GraphicsContext, at p: CGPoint, size s: CGFloat, angle: CGFloat, dark: Color, light: Color) {
        var g = ctx
        g.translateBy(x: p.x, y: p.y)
        g.rotate(by: .radians(Double(angle) + .pi / 2))
        var leaf = Path()
        leaf.move(to: .zero)
        leaf.addCurve(to: CGPoint(x: 0, y: s * 2), control1: CGPoint(x: s * 1.1, y: s * 0.3), control2: CGPoint(x: s * 0.7, y: s * 1.6))
        leaf.addCurve(to: .zero, control1: CGPoint(x: -s * 0.7, y: s * 1.6), control2: CGPoint(x: -s * 1.1, y: s * 0.3))
        g.fill(leaf, with: .linearGradient(Gradient(colors: [light, dark]), startPoint: CGPoint(x: -s, y: 0), endPoint: CGPoint(x: s, y: s * 2)))
        var vein = Path()
        vein.move(to: CGPoint(x: 0, y: s * 0.2)); vein.addLine(to: CGPoint(x: 0, y: s * 1.7))
        g.stroke(vein, with: .color(.white.opacity(0.35)), lineWidth: 0.5)
    }
}
