#if DEBUG
import AppKit
import SwiftUI

/// Geliştirme aracı: `Nook --snapshot <klasör>` çentiğin hallerini PNG olarak çizer ve çıkar.
@MainActor
enum Snapshot {
    static func runIfRequested() -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return false }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NotchRootView.snapshotMode = true
        TextureCache.prewarm()
        let vm = NotchViewModel.shared
        let settings = SettingsStore.shared
        let saved = (settings.shape, settings.skin, settings.animation)
        settings.animation = .spring
        vm.screen = args.contains("--notch")
            ? ScreenNotchInfo(hasNotch: true, notchSize: CGSize(width: 200, height: 32), menuBarHeight: 32)
            : .fallback

        func render(_ name: String) {
            renderView(name, NotchRootView()
                .frame(width: NotchWindowController.canvas.width, height: NotchWindowController.canvas.height))
        }
        func renderView<V: View>(_ name: String, _ content: V) {
            let view = content.background(Color(white: 0.55))
            let r = ImageRenderer(content: view)
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent("\(name).png"))
            }
        }

        for shape in NotchStyle.allCases {
            settings.shape = shape
            render("closed-\(shape.rawValue)")
        }
        settings.shape = .classic
        vm.peek("futbol-web hazır · :3000", icon: "bolt.fill", tint: .green)
        render("closed-peek")
        vm.peek = nil

        vm.open()
        for tab in NotchTab.allCases {
            vm.tab = tab
            render("open-\(tab.rawValue)")
        }
        vm.tab = .tools
        for skin in Skin.allCases {
            settings.skin = skin
            render("skin-\(skin.rawValue)")
        }
        // Süsler: kapalı ve açık
        settings.skin = .black
        for acc in Accessory.allCases where acc != .none {
            settings.accessory = acc
            vm.close()
            render("acc-\(acc.rawValue)-closed")
            // Dokunulmuş hali: fare biraz sağdan değmiş, hareketin ortası
            AccessoryTouch.shared.field = RippleField()
            AccessoryTouch.shared.field.add(x: 24, power: 1, at: Date().addingTimeInterval(-0.2))
            render("acc-\(acc.rawValue)-touch")
            AccessoryTouch.shared.field = RippleField()
            vm.open()
            vm.tab = .media
            render("acc-\(acc.rawValue)-open")
            AccessoryTouch.shared.field.add(x: -120, power: 1, at: Date().addingTimeInterval(-0.22))
            render("acc-\(acc.rawValue)-open-touch")
            AccessoryTouch.shared.field = RippleField()
        }
        settings.accessory = .none

        // Yüzen buton
        let fc = FloatingController()
        for skin in [Skin.black, .walnut, .aurora] {
            settings.skin = skin
            vm.close()
            renderView("float-button-\(skin.rawValue)", FloatingButtonView(controller: fc).frame(width: 120, height: 120))
        }
        settings.skin = .carbon
        vm.open()
        vm.tab = .projects
        renderView("float-panel", FloatingExpandedView().frame(width: 720, height: 420))
        _ = fc

        settings.shape = saved.0; settings.skin = saved.1; settings.animation = saved.2
        return true
    }

    /// `Nook --stress <süs> [open]`: gerçek pencerede süse saniyede ~4 kez dokunur (performans ölçümü için).
    static func runStress() -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--stress"), i + 1 < args.count,
              let acc = Accessory(rawValue: args[i + 1]) else { return false }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        SettingsStore.shared.accessory = acc
        let controller = NotchWindowController()
        let vm = NotchViewModel.shared
        if args.contains("open") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { vm.open(); vm.isPinned = true; print("açıldı", vm.isOpen) } }
        var n = 0
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            n += 1
            vm.touch(x: CGFloat((n * 53) % 300) - 150, power: n % 4 == 0 ? 1 : 0.55)
        }
        // --shot <dosya>: 2.5 sn sonra kendi penceremizin gerçek görüntüsünü kaydet
        if let si = args.firstIndex(of: "--shot"), si + 1 < args.count {
            let out = args[si + 1]
            let delay = args.firstIndex(of: "--shot-delay").flatMap { Double(args[$0 + 1]) } ?? 2.5
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                typealias Fn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
                guard let h = dlopen(nil, RTLD_NOW), let sym = dlsym(h, "CGWindowListCreateImage"),
                      let win = NSApp.windows.first(where: { $0 is NotchPanel }) else { print("shot: yok"); exit(1) }
                let fn = unsafeBitCast(sym, to: Fn.self)
                // .optionIncludingWindow = 8, .boundsIgnoreFraming = 1, .bestResolution = 8
                guard let img = fn(.null, 8, UInt32(win.windowNumber), 1 | 8)?.takeRetainedValue() else { print("shot: izin yok"); exit(1) }
                print("isOpen:", NotchViewModel.shared.isOpen, "expandH:", NotchViewModel.shared.expandH)
                let rep = NSBitmapImageRep(cgImage: img)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                print("shot:", img.width, img.height)
                exit(0)
            }
        }
        _ = controller
        app.run()
        return true
    }

    /// `Nook --bench`: süslerin bir karesini çizmenin kaç ms sürdüğünü ölçer (ekrandan bağımsız).
    static func runBench() -> Bool {
        guard CommandLine.arguments.contains("--bench") else { return false }
        var field = RippleField()
        let t0 = Date()
        field.add(x: 30, power: 1, at: t0)
        func bench<V: View>(_ name: String, _ make: (Date) -> V) {
            let frames = 90
            var total = 0.0
            for i in 0..<frames {
                let r = ImageRenderer(content: make(t0.addingTimeInterval(0.1 + Double(i) / 60)))
                r.scale = 2
                let s = Date()
                _ = r.cgImage
                total += Date().timeIntervalSince(s)
            }
            print(String(format: "%@: %.2f ms/kare", name, total / Double(frames) * 1000))
        }
        bench("dantel kapalı") { LaceView(band: 0, tip: 50, field: field, date: $0).frame(width: 220, height: 50) }
        bench("dantel açık") { LaceView(band: 9, tip: 15, field: field, date: $0).frame(width: 636, height: 26) }
        bench("nazar") { _ in EvilEyeCharm(field: field, stringLength: 12) }
        bench("ışıklar açık") { _ in StringLights(field: field, twinkle: true, sag: 6).frame(width: 600) }
        bench("püskül açık") { _ in TasselFringe(field: field).frame(width: 600) }
        bench("sarmaşık açık") { _ in FlowerVine(field: field, hang: 26).frame(width: 600) }
        bench("buz açık") { _ in IcicleRow(long: true, field: field).frame(width: 600) }
        return true
    }

    /// `Nook --detect <klasör>…`: komut önerilerini yazdırır. `--discover`: bulunan projeleri yazdırır.
    static func runDetect() -> Bool {
        let args = CommandLine.arguments
        if args.contains("--discover") {
            for f in CommandDetector.discover(excluding: []) { print(f.url.lastPathComponent, "→", f.command.isEmpty ? "(yok)" : f.command) }
            return true
        }
        guard let i = args.firstIndex(of: "--detect") else { return false }
        for path in args[(i + 1)...] {
            print("==", (path as NSString).lastPathComponent)
            for s in CommandDetector.suggestions(at: URL(fileURLWithPath: path)).prefix(6) {
                print(String(format: "  %3d  %@   [%@ · %@]", s.score, s.command, s.title, s.source))
            }
        }
        return true
    }

    /// `Nook --selftest-camera`: kamerayı pencerede açıp kapatır, donma olup olmadığını ölçer.
    static func runCameraSelfTest() -> Bool {
        guard CommandLine.arguments.contains("--selftest-camera") else { return false }
        let cam = CameraRecorder.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 200), styleMask: [.borderless], backing: .buffered, defer: false)
        func spin(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        for round in 1...3 {
            cam.openPreview()
            let d = Date().addingTimeInterval(5)
            while !cam.isPreviewing && !cam.denied && Date() < d { spin(0.1) }
            if cam.denied { print("kamera izni yok, test atlandı"); return true }
            window.contentView = NSHostingView(rootView: CameraPreview(recorder: cam).frame(width: 320, height: 200))
            window.orderFrontRegardless()
            spin(1.5)
            print("tur \(round): açık, oturum çalışıyor =", cam.session.isRunning)
            // En kötü senaryo: önizleme kaldırılırken kamera da kapatılıyor
            let t0 = Date()
            window.contentView = NSView()
            cam.closePreview()
            let d2 = Date().addingTimeInterval(6)
            while cam.isPreviewing && Date() < d2 { spin(0.05) }
            print("tur \(round): kapandı =", !cam.isPreviewing, String(format: "(%.2f sn)", Date().timeIntervalSince(t0)))
        }
        return true
    }

    /// `Nook --selftest-run <klasör>`: projeyi çalıştırır, portu bekler, durdurur ve sonucu yazar.
    static func runProjectSelfTest() -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--selftest-run"), i + 1 < args.count else { return false }
        let url = URL(fileURLWithPath: args[i + 1])
        let cmd = ProjectStore.detectCommand(at: url)
        print("algılanan komut:", cmd)
        let store = ProjectStore.shared
        let project = Project(name: "selftest", path: url.path, command: cmd)
        store.run(project)
        let deadline = Date().addingTimeInterval(15)
        while store.state(project).port == nil && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        print("çalışıyor:", store.state(project).isRunning, "port:", store.state(project).port.map(String.init) ?? "yok")
        if let h = args.firstIndex(of: "--hold"), h + 1 < args.count, let secs = Double(args[h + 1]) {
            RunLoop.main.run(until: Date().addingTimeInterval(secs))
        }
        store.stop(project)
        let stopDeadline = Date().addingTimeInterval(6)
        while store.state(project).isRunning && Date() < stopDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        print("durum:", store.state(project).status)
        print("log:", store.state(project).logs.suffix(4).joined(separator: " | "))
        return true
    }
}
#endif
