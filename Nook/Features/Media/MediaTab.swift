import SwiftUI

struct MediaTab: View {
    @ObservedObject private var nowPlaying = NowPlayingModel.shared
    @ObservedObject private var screenRec = ScreenRecorder.shared
    @ObservedObject private var camera = CameraRecorder.shared
    @ObservedObject private var mic = MicrophoneControl.shared

    var body: some View {
        if camera.isPreviewing {
            cameraPanel
                .onDisappear { if !camera.isRecording { camera.closePreview() } }
        } else {
            VStack(spacing: 12) {
                nowPlayingCard
                HStack(spacing: 8) {
                    NookTile(symbol: "camera.viewfinder", title: "Ekran görüntüsü", subtitle: "Bölge seç") { Screenshot.captureRegion() }
                    NookTile(symbol: screenRec.isRecording ? "stop.circle.fill" : "record.circle", title: "Ekran kaydı",
                             subtitle: screenRec.isRecording ? screenRec.elapsed.mmss : "Tüm ekran",
                             active: screenRec.isRecording, tint: .red) { screenRec.toggle() }
                    NookTile(symbol: "video.fill", title: "Kamera", subtitle: "Önizle ve kaydet") { camera.openPreview() }
                    NookTile(symbol: mic.isMuted ? "mic.slash.fill" : "mic.fill", title: "Mikrofon",
                             subtitle: mic.isMuted ? "Kapalı" : "Açık", active: mic.isMuted, tint: .red) { mic.toggle() }
                }
                if camera.denied {
                    Text("Kamera izni verilmedi. Sistem Ayarları → Gizlilik → Kamera'dan Eave'e izin ver.")
                        .font(.system(size: 11)).foregroundStyle(.orange)
                }
            }
            .onAppear { DispatchQueue.main.async { mic.refresh() } }
        }
    }

    @ViewBuilder private var nowPlayingCard: some View {
        if let t = nowPlaying.track {
            HStack(spacing: 12) {
                ArtworkView(track: t, size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(t.artist).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    Text(t.app.displayName).font(.system(size: 10)).foregroundStyle(.tertiary)
                }
                Spacer()
                HStack(spacing: 14) {
                    playerButton("backward.fill", 14) { nowPlaying.previous() }
                    playerButton(t.isPlaying ? "pause.fill" : "play.fill", 20) { nowPlaying.playPause() }
                    playerButton("forward.fill", 14) { nowPlaying.next() }
                }
                .padding(.trailing, 6)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.07)))
        } else {
            HStack(spacing: 12) {
                Image(systemName: "music.note.list").font(.system(size: 22)).foregroundStyle(.secondary)
                    .frame(width: 56, height: 56)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.06)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Şu an çalan bir şey yok").font(.system(size: 13, weight: .semibold))
                    Text("Spotify veya Müzik'te bir şey açınca burada görünür.").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.07)))
        }
    }

    private func playerButton(_ symbol: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    private var cameraPanel: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .topLeading) {
                CameraPreview(recorder: camera)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                if camera.isRecording {
                    HStack(spacing: 5) {
                        PulsingDot(color: .red)
                        Text(camera.elapsed.mmss).monospacedDigit()
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .foregroundStyle(.white)
                    .padding(8)
                }
            }
            .frame(height: 200)
            HStack {
                Button { camera.closePreview() } label: {
                    Label(camera.isClosing ? "Kapanıyor…" : "Kapat", systemImage: "xmark")
                }
                .buttonStyle(.bordered).controlSize(.small)
                .disabled(camera.isClosing)
                Spacer()
                Button { camera.toggleRecording() } label: {
                    ZStack {
                        Circle().strokeBorder(Color.primary.opacity(0.8), lineWidth: 3).frame(width: 40, height: 40)
                        RoundedRectangle(cornerRadius: camera.isRecording ? 4 : 15)
                            .fill(Color.red)
                            .frame(width: camera.isRecording ? 16 : 30, height: camera.isRecording ? 16 : 30)
                    }
                    .animation(.spring(response: 0.3), value: camera.isRecording)
                }
                .buttonStyle(PressableStyle())
                Spacer()
                Text("Filmler/Eave").font(.system(size: 10)).foregroundStyle(.secondary).frame(width: 70)
            }
        }
    }
}
