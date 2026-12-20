import SwiftUI

struct SystemTab: View {
    @ObservedObject private var audio = AudioController.shared
    @ObservedObject private var stats = SystemStats.shared
    @ObservedObject private var actions = SystemActions.shared
    @ObservedObject private var mic = MicrophoneControl.shared
    @State private var brightness: Double = Double(Brightness.get() ?? 0.7)
    @State private var hasBrightness = Brightness.get() != nil

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { audio.toggleMute() } label: {
                    Image(systemName: audio.muted || audio.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(width: 20)
                }
                .buttonStyle(.plain)
                Slider(value: Binding(get: { audio.volume }, set: { audio.volume = $0; audio.setVolume($0) }), in: 0...100)
                    .controlSize(.small)
                Text("\(Int(audio.volume))").font(.system(size: 11)).monospacedDigit().frame(width: 24)
                Menu {
                    ForEach(audio.devices) { d in
                        Button { audio.select(d.id) } label: {
                            if d.id == audio.currentDevice { Label(d.name, systemImage: "checkmark") } else { Text(d.name) }
                        }
                    }
                } label: {
                    Label(audio.devices.first(where: { $0.id == audio.currentDevice })?.name ?? "Çıkış", systemImage: "hifispeaker.fill")
                        .font(.system(size: 11))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .nookRow()

            HStack(spacing: 10) {
                Image(systemName: "sun.max.fill").frame(width: 20)
                if hasBrightness {
                    Slider(value: Binding(get: { brightness }, set: { brightness = $0; Brightness.set(Float($0)) }), in: 0...1)
                        .controlSize(.small)
                    Text("\(Int(brightness * 100))").font(.system(size: 11)).monospacedDigit().frame(width: 24)
                } else {
                    Text("Bu ekranda parlaklık kontrolü desteklenmiyor").font(.system(size: 11)).foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .nookRow()

            HStack(spacing: 8) {
                NookTile(symbol: actions.isDark ? "moon.fill" : "sun.max", title: "Karanlık mod",
                         subtitle: actions.isDark ? "Açık" : "Kapalı", active: actions.isDark, tint: .indigo) { actions.toggleDarkMode() }
                NookTile(symbol: actions.desktopIconsVisible ? "menubar.dock.rectangle" : "eye.slash", title: "Masaüstü",
                         subtitle: actions.desktopIconsVisible ? "İkonlar görünür" : "İkonlar gizli",
                         active: !actions.desktopIconsVisible, tint: .teal) { actions.toggleDesktopIcons() }
                NookTile(symbol: mic.isMuted ? "mic.slash.fill" : "mic.fill", title: "Mikrofon",
                         subtitle: mic.isMuted ? "Kapalı" : "Açık", active: mic.isMuted, tint: .red) { mic.toggle() }
                NookTile(symbol: "moon.circle", title: "Odak", subtitle: "Ayarları aç") { actions.openFocusSettings() }
                NookTile(symbol: "display", title: "Ekranı uyut", subtitle: "Hemen") { actions.sleepDisplay() }
            }

            HStack(spacing: 8) {
                stat("cpu", "İşlemci", String(format: "%%%.0f", stats.cpu), stats.cpu / 100, .blue)
                stat("memorychip", "Bellek", String(format: "%.1f / %.0f GB", stats.memUsedGB, stats.memTotalGB),
                     stats.memUsedGB / max(stats.memTotalGB, 1), .purple)
                if let b = stats.battery {
                    stat(b.symbol, b.isCharging ? "Şarj oluyor" : "Pil", "%\(b.level)", Double(b.level) / 100, b.level < 20 ? .red : .green)
                }
            }
            .onTapGesture(count: 2) { actions.openActivityMonitor() }
        }
        .onAppear {
            // AppleScript'leri görünüm güncellemesinin dışında çalıştır.
            DispatchQueue.main.async {
                audio.refresh()
                actions.refresh()
                mic.refresh()
                if let b = Brightness.get() { brightness = Double(b) }
            }
        }
    }

    private func stat(_ symbol: String, _ title: String, _ value: String, _ fraction: Double, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: symbol).foregroundStyle(tint)
                Text(title).foregroundStyle(.secondary)
            }
            .font(.system(size: 10.5, weight: .medium))
            Text(value).font(.system(size: 13, weight: .semibold)).monospacedDigit()
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule().fill(tint).frame(width: g.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.07)))
    }
}
