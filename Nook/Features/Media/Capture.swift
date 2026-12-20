import AppKit
import AVFoundation
import ScreenCaptureKit
import SwiftUI

// MARK: Ekran görüntüsü

enum Screenshot {
    /// Bölge seçtirir, ~/Pictures/Eave'a kaydeder ve panoya kopyalar.
    static func captureRegion() {
        NotchViewModel.shared.close()
        let url = Folders.pictures.appendingPathComponent("Ekran Görüntüsü \(Folders.stamp()).png")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-i", "-o", url.path]
                try? p.run()
                p.waitUntilExit()
                DispatchQueue.main.async {
                    guard FileManager.default.fileExists(atPath: url.path) else { return }
                    if let img = NSImage(contentsOf: url) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([img])
                    }
                    NotchViewModel.shared.peek("Görüntü kaydedildi ve kopyalandı", icon: "camera.viewfinder", tint: .blue) {
                        Folders.reveal(url)
                    }
                }
            }
        }
    }
}

// MARK: Ekran kaydı (ScreenCaptureKit)

final class ScreenRecorder: NSObject, ObservableObject, SCRecordingOutputDelegate {
    static let shared = ScreenRecorder()
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed = 0

    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var url: URL?
    private var tick: Timer?

    func toggle() { isRecording ? stop() : start() }

    func start() {
        NotchViewModel.shared.close()
        Task { @MainActor in
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else { return }
                let me = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
                let filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])
                let config = SCStreamConfiguration()
                let scale = Int(NSScreen.main?.backingScaleFactor ?? 2)
                config.width = display.width * scale
                config.height = display.height * scale
                config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
                config.showsCursor = true

                let url = Folders.movies.appendingPathComponent("Ekran Kaydı \(Folders.stamp()).mov")
                let oc = SCRecordingOutputConfiguration()
                oc.outputURL = url
                oc.outputFileType = .mov
                oc.videoCodecType = .hevc
                let out = SCRecordingOutput(configuration: oc, delegate: self)

                let stream = SCStream(filter: filter, configuration: config, delegate: nil)
                try stream.addRecordingOutput(out)
                try await stream.startCapture()

                self.stream = stream
                self.output = out
                self.url = url
                self.elapsed = 0
                self.isRecording = true
                self.tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.elapsed += 1 }
            } catch {
                NotchViewModel.shared.peek("Ekran kaydı izni gerekli", icon: "exclamationmark.triangle.fill", tint: .orange) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                }
            }
        }
    }

    func stop() {
        guard let stream else { return }
        tick?.invalidate()
        Task { @MainActor in
            try? await stream.stopCapture()
            self.stream = nil
            self.output = nil
            self.isRecording = false
            if let url = self.url {
                NotchViewModel.shared.peek("Ekran kaydı kaydedildi", icon: "record.circle", tint: .red) { Folders.reveal(url) }
            }
        }
    }
}

// MARK: Kamera kaydı

final class CameraRecorder: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    static let shared = CameraRecorder()
    let session = AVCaptureSession()
    @Published private(set) var isPreviewing = false
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed = 0
    @Published private(set) var denied = false

    private let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "nook.camera")

    /// Uygulama boyunca yaşayan önizleme görünümü.
    lazy var previewView: NSView = {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer = layer
        view.wantsLayer = true
        return view
    }()
    private var configured = false
    private var tick: Timer?

    func openPreview() {
        guard !isPreviewing, !isClosing else { return }
        AVCaptureDevice.requestAccess(for: .video) { ok in
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                DispatchQueue.main.async {
                    guard ok else { self.denied = true; return }
                    self.denied = false
                    self.configure()
                    self.isPreviewing = true
                    NotchViewModel.shared.isPinned = true
                    self.queue.async { self.session.startRunning() }
                }
            }
        }
    }

    private var closeAfterRecording = false
    @Published private(set) var isClosing = false

    /// Sıra önemli: önce kayıt biter, sonra oturum arka planda durur, ancak ondan sonra
    /// önizleme ekrandan kaldırılır. Önizleme katmanı oturum çalışırken kaldırılırsa
    /// AVFoundation ana thread'i kilitler ve uygulama donar.
    func closePreview() {
        guard isPreviewing, !isClosing else { return }
        isClosing = true
        if output.isRecording {
            closeAfterRecording = true
            output.stopRecording()
            return
        }
        finishClose()
    }

    private func finishClose() {
        closeAfterRecording = false
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async {
                self.isPreviewing = false
                self.isClosing = false
                NotchViewModel.shared.isPinned = false
            }
        }
    }

    private func configure() {
        guard !configured else { return }
        configured = true
        session.beginConfiguration()
        session.sessionPreset = .high
        if let cam = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: cam), session.canAddInput(input) {
            session.addInput(input)
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
           let mic = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: mic), session.canAddInput(input) {
            session.addInput(input)
        }
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
    }

    func toggleRecording() {
        if output.isRecording {
            output.stopRecording()
        } else {
            let url = Folders.movies.appendingPathComponent("Kamera \(Folders.stamp()).mov")
            output.startRecording(to: url, recordingDelegate: self)
            isRecording = true
            elapsed = 0
            tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.elapsed += 1 }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async {
            self.tick?.invalidate()
            self.isRecording = false
            NotchViewModel.shared.peek("Kamera kaydı kaydedildi", icon: "video.fill", tint: .red) { Folders.reveal(outputFileURL) }
            if self.closeAfterRecording { self.finishClose() }
        }
    }
}

/// Önizleme katmanı kamera nesnesinde kalıcı olarak tutulur ve hiç yok edilmez.
/// Katman, oturum çalışırken yok edilirse AVFoundation ana thread'i kilitliyor.
struct CameraPreview: NSViewRepresentable {
    let recorder: CameraRecorder
    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        container.wantsLayer = true
        let preview = recorder.previewView
        preview.removeFromSuperview()
        preview.frame = container.bounds
        preview.autoresizingMask = [.width, .height]
        container.addSubview(preview)
        return container
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: Mikrofon

final class MicrophoneControl: ObservableObject {
    static let shared = MicrophoneControl()
    @Published private(set) var isMuted = false
    private var previous = 75

    // Not: init içinde AppleScript çalıştırma. AppleScript beklerken run loop döner,
    // SwiftUI bu sırada `shared`a tekrar erişirse dispatch_once kendini kilitler ve uygulama çöker.
    private init() {}

    func refresh() {
        Shell.appleScriptAsync("input volume of (get volume settings)") { r in
            guard let r, let n = Int(r) else { return }
            self.isMuted = n == 0
            if n > 0 { self.previous = n }
        }
    }

    func toggle() {
        let target = isMuted ? previous : 0
        isMuted = target == 0
        Shell.appleScriptAsync("set volume input volume \(target)")
        NotchViewModel.shared.peek(isMuted ? "Mikrofon kapalı" : "Mikrofon açık",
                                   icon: isMuted ? "mic.slash.fill" : "mic.fill", tint: isMuted ? .red : .green)
    }
}
