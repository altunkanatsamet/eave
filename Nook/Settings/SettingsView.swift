import Carbon
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            AppearanceSettings().tabItem { Label("Görünüm", systemImage: "paintbrush.fill") }
            GeneralSettings().tabItem { Label("Genel", systemImage: "gearshape.fill") }
            AboutSettings().tabItem { Label("Hakkında", systemImage: "info.circle.fill") }
        }
        .frame(width: 660, height: 640)
    }
}

// MARK: Görünüm

private struct AppearanceSettings: View {
    @ObservedObject private var settings = SettingsStore.shared
    private let four = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)
    private let three = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                section("Mod", note: "Çentik istemeyenler için ekranda gezen, kenara yapışan bir buton da var.") {
                    HStack(spacing: 12) {
                        ForEach(DisplayMode.allCases) { m in ModeCard(mode: m) }
                    }
                }
                if settings.mode == .notch {
                    section("Şekil") {
                        HStack(spacing: 10) {
                            ForEach(NotchStyle.allCases) { s in
                                choice(title: s.title, symbol: s.symbol, premium: false, selected: settings.shape == s) {
                                    settings.shape = s
                                    preview()
                                }
                            }
                        }
                    }
                }
                section("Açılma animasyonu") {
                    LazyVGrid(columns: three, spacing: 10) {
                        ForEach(NotchAnimation.allCases) { a in
                            choice(title: a.title, symbol: a.symbol, premium: a.isPremium, selected: settings.animation == a) {
                                guard PremiumGate.isUnlocked(a) else { return }
                                settings.animation = a
                                preview()
                            }
                        }
                    }
                }
                section("Kaplama", note: PremiumGate.demoUnlockAll
                        ? "Demo sürüm: premium kaplamaların hepsi açık. İleride ücretli olacaklar."
                        : "Premium kaplamalar Eave Pro ile açılır.") {
                    LazyVGrid(columns: four, spacing: 12) {
                        ForEach(Skin.allCases) { skin in SkinCard(skin: skin) }
                    }
                }
                if settings.mode == .notch {
                    section("Süs", note: "Çentiğe takılan küçük aksesuarlar. Hepsi premium.") {
                        LazyVGrid(columns: four, spacing: 12) {
                            ForEach(Accessory.allCases) { a in AccessoryCard(accessory: a) { preview(duration: 2.2) } }
                        }
                    }
                }
                Button { preview(duration: 2.5) } label: { Label("Önizle", systemImage: "eye") }
            }
            .padding(24)
        }
    }

    private func preview(duration: Double = 1.4) {
        let vm = NotchViewModel.shared
        vm.close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            vm.open()
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { vm.close() }
        }
    }

    private func section<C: View>(_ title: String, note: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func choice(title: String, symbol: String, premium: Bool, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 18))
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
            .overlay(alignment: .topTrailing) { if premium { ProBadge().padding(5) } }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

struct ProBadge: View {
    var body: some View {
        Text("PRO").font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Capsule().fill(Color.purple.opacity(0.2)))
            .foregroundStyle(.purple)
    }
}

private struct ModeCard: View {
    let mode: DisplayMode
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        let selected = settings.mode == mode
        Button {
            NotchViewModel.shared.close()
            settings.mode = mode
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06))
                    if mode == .notch {
                        NotchShape(ear: 5, topRadius: 0, bottomRadius: 9)
                            .fill(.black).frame(width: 90, height: 22)
                            .frame(maxHeight: .infinity, alignment: .top)
                    } else {
                        Circle().fill(.black).frame(width: 30, height: 30)
                            .overlay(NotchShape(ear: 2, topRadius: 0, bottomRadius: 3).fill(.white).frame(width: 14, height: 5))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                            .padding(.trailing, 10)
                    }
                }
                .frame(height: 64)
                VStack(spacing: 2) {
                    Text(mode.title).font(.system(size: 12, weight: .semibold))
                    Text(mode == .notch ? "Ekranın üstünde, çentikte" : "Sürüklenir, kenara yapışır")
                        .font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.accentColor.opacity(0.12) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private struct AccessoryCard: View {
    let accessory: Accessory
    let onPick: () -> Void
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        let selected = settings.accessory == accessory
        Button {
            guard PremiumGate.isUnlocked(accessory) else { return }
            settings.accessory = accessory
            if accessory != .none { onPick() }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.55))
                    let shape = NotchShape(ear: 6, topRadius: 0, bottomRadius: 12)
                    shape.fill(.black).frame(width: 104, height: 30)
                    switch accessory {
                    case .lace:
                        LaceView(band: 0, tip: 44).frame(width: 110, height: 44)
                    case .evilEye:
                        EvilEyeCharm(stringLength: 8).offset(y: 30)
                    case .icicles:
                        IcicleRow(long: false).padding(.horizontal, 16).frame(width: 104).offset(y: 28)
                    case .lights:
                        StringLights(sag: 4.5).padding(.horizontal, 14).frame(width: 104).offset(y: 27)
                    case .tassels:
                        TasselFringe().padding(.horizontal, 18).frame(width: 104).offset(y: 28)
                    case .vine:
                        FlowerVine(hang: 16).padding(.horizontal, 16).frame(width: 104).offset(y: 25)
                    case .none:
                        EmptyView()
                    }
                }
                .frame(height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topTrailing) { if accessory.isPremium { ProBadge().padding(5) } }
                VStack(spacing: 1) {
                    Text(accessory.title).font(.system(size: 11, weight: .medium))
                    Text(accessory.subtitle).font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.accentColor.opacity(0.12) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private struct SkinCard: View {
    let skin: Skin
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        let selected = settings.skin == skin
        let unlocked = PremiumGate.isUnlocked(skin)
        Button {
            if unlocked { settings.skin = skin }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.55))
                    let shape = NotchShape(ear: 6, topRadius: 0, bottomRadius: 12)
                    ZStack {
                        SkinBackground(skin: skin)
                        if skin.hasStitch {
                            shape.inset(by: 3.5).stroke(Color(red: 0.8, green: 0.62, blue: 0.42), style: StrokeStyle(lineWidth: 0.9, dash: [3, 2]))
                        }
                    }
                    .frame(width: 104, height: 34)
                    .clipShape(shape)
                    .overlay { SkinFinish(shape: shape, skin: skin) }
                }
                .frame(height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topTrailing) { if skin.isPremium { ProBadge().padding(5) } }
                HStack(spacing: 4) {
                    if !unlocked { Image(systemName: "lock.fill").font(.system(size: 9)) }
                    Text(skin.title).font(.system(size: 11, weight: .medium))
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.accentColor.opacity(0.12) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: Genel

private struct GeneralSettings: View {
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var vm = NotchViewModel.shared

    var body: some View {
        Form {
            Section("Çentik") {
                Toggle("Çentiksiz ekranlarda sahte çentik göster", isOn: $settings.showFakeNotch)
                    .disabled(vm.screen.hasNotch)
                if vm.screen.hasNotch {
                    Text("Bu Mac'te gerçek çentik var. Eave onun üstüne oturur.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Kapalıyken gizlesen bile fareyi ekranın üst ortasına götürünce açılır.").font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Kapalı çentikte canlı etkinlikleri göster", isOn: $settings.showLiveActivities)
                Text("Çalışan projeler, müzik, kayıt ve zamanlayıcı çentiğin iki yanında görünür.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Açılma") {
                Toggle("Fare üstüne gelince aç", isOn: $settings.openOnHover)
                if settings.openOnHover {
                    LabeledContent("Bekleme süresi") {
                        HStack {
                            Slider(value: $settings.hoverDelay, in: 0...0.6, step: 0.05)
                            Text(String(format: "%.2f sn", settings.hoverDelay)).monospacedDigit().frame(width: 56)
                        }
                    }
                }
                LabeledContent("Klavye kısayolu") { Text("⌥ Space").font(.system(.body, design: .rounded).weight(.semibold)) }
            }
            Section("Sistem") {
                Toggle("Oturum açınca Eave'i başlat", isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
                Button("Gizlilik izinlerini aç") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
                }
            }
            Section {
                Button("Eave'den çık", role: .destructive) { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Hakkında

private struct AboutSettings: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
            Text("Eave").font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Sürüm \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1") · Demo")
                .foregroundStyle(.secondary)
            Text("Mac'in çentiğini hızlı bir araç kutusuna çevirir: projeler, medya, kayıt, pano, dosya rafı ve daha fazlası.")
                .multilineTextAlignment(.center).frame(width: 380).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                Label("Görüntüler: Resimler/Eave", systemImage: "photo")
                Label("Kayıtlar: Filmler/Eave", systemImage: "film")
                Label("Kısayol: ⌥ Space", systemImage: "keyboard")
            }
            .font(.callout)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
