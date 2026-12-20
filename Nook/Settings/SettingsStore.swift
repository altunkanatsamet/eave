import SwiftUI
import ServiceManagement

final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    private let d = UserDefaults.standard

    @Published var shape: NotchStyle { didSet { d.set(shape.rawValue, forKey: "shape") } }
    @Published var animation: NotchAnimation { didSet { d.set(animation.rawValue, forKey: "animation") } }
    @Published var skin: Skin { didSet { d.set(skin.rawValue, forKey: "skin") } }
    /// Çentiksiz ekranlarda sahte çentiği göster.
    @Published var showFakeNotch: Bool { didSet { d.set(showFakeNotch, forKey: "showFakeNotch") } }
    @Published var openOnHover: Bool { didSet { d.set(openOnHover, forKey: "openOnHover") } }
    @Published var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: "hoverDelay") } }
    @Published var showLiveActivities: Bool { didSet { d.set(showLiveActivities, forKey: "liveActivities") } }
    @Published var accessory: Accessory { didSet { d.set(accessory.rawValue, forKey: "accessory") } }
    /// Çentik mi, yüzen buton mu?
    @Published var mode: DisplayMode { didSet { d.set(mode.rawValue, forKey: "mode") } }
    /// Yüzen butonun ekrandaki yeri (sol alt köşe, ekran koordinatı). nil → varsayılan.
    var floatingOrigin: CGPoint? {
        get {
            guard d.object(forKey: "floatX") != nil else { return nil }
            return CGPoint(x: d.double(forKey: "floatX"), y: d.double(forKey: "floatY"))
        }
        set {
            if let p = newValue { d.set(p.x, forKey: "floatX"); d.set(p.y, forKey: "floatY") }
        }
    }

    private init() {
        shape = NotchStyle(rawValue: d.string(forKey: "shape") ?? "") ?? .classic
        animation = NotchAnimation(rawValue: d.string(forKey: "animation") ?? "") ?? .spring
        skin = Skin(rawValue: d.string(forKey: "skin") ?? "") ?? .black
        showFakeNotch = d.object(forKey: "showFakeNotch") as? Bool ?? true
        openOnHover = d.object(forKey: "openOnHover") as? Bool ?? true
        hoverDelay = d.object(forKey: "hoverDelay") as? Double ?? 0.12
        showLiveActivities = d.object(forKey: "liveActivities") as? Bool ?? true
        accessory = Accessory(rawValue: d.string(forKey: "accessory") ?? "") ?? .none
        mode = DisplayMode(rawValue: d.string(forKey: "mode") ?? "") ?? .notch
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Eave: oturum açılışı ayarlanamadı: \(error)")
            }
        }
    }
}
