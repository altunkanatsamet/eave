import AppKit
import CoreAudio
import IOKit.ps
import SwiftUI

// MARK: Ses

struct AudioDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let name: String
}

final class AudioController: ObservableObject {
    static let shared = AudioController()
    @Published var volume: Double = 50
    @Published private(set) var muted = false
    @Published private(set) var devices: [AudioDevice] = []
    @Published private(set) var currentDevice: AudioDeviceID = 0

    private var pendingVolume: Int?
    private var volumeInFlight = false

    func refresh() {
        Shell.appleScriptAsync("(output volume of (get volume settings) as string) & \"|\" & (output muted of (get volume settings) as string)") { r in
            guard let r else { return }
            let parts = r.split(separator: "|")
            if let v = parts.first.flatMap({ Double($0) }) { self.volume = v }
            self.muted = parts.count > 1 && parts[1] == "true"
        }
        devices = Self.outputDevices()
        currentDevice = Self.defaultOutput()
    }

    /// Slider sürüklenirken her değeri değil, en son değeri gönderir.
    func setVolume(_ v: Double) {
        pendingVolume = Int(v)
        if muted && v > 0 { muted = false }
        flushVolume()
    }

    private func flushVolume() {
        guard !volumeInFlight, let v = pendingVolume else { return }
        pendingVolume = nil
        volumeInFlight = true
        Shell.appleScriptAsync("set volume output volume \(v)") { _ in
            self.volumeInFlight = false
            self.flushVolume()
        }
    }

    func toggleMute() {
        muted.toggle()
        Shell.appleScriptAsync("set volume output muted \(muted)")
    }

    func select(_ id: AudioDeviceID) {
        var dev = id
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil,
                                   UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
        currentDevice = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.refresh() }
    }

    private static func defaultOutput() -> AudioDeviceID {
        var dev = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev)
        return dev
    }

    private static func outputDevices() -> [AudioDevice] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }

        return ids.compactMap { id in
            var streamAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                                                        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
            var streamSize: UInt32 = 0
            AudioObjectGetPropertyDataSize(id, &streamAddr, 0, nil, &streamSize)
            guard streamSize > 0 else { return nil }

            var nameAddr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName,
                                                      mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &nameAddr, 0, nil, &nameSize, &name) == noErr, let n = name?.takeRetainedValue() else { return nil }
            return AudioDevice(id: id, name: n as String)
        }
    }
}

// MARK: Parlaklık (dahili ekran)

enum Brightness {
    private typealias GetFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (UInt32, Float) -> Int32
    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    private static var displayID: UInt32 {
        for screen in NSScreen.screens {
            if let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
               CGDisplayIsBuiltin(n.uint32Value) != 0 { return n.uint32Value }
        }
        return CGMainDisplayID()
    }

    static func get() -> Float? {
        guard let h = handle, let sym = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        var v: Float = 0
        return unsafeBitCast(sym, to: GetFn.self)(displayID, &v) == 0 ? v : nil
    }

    static func set(_ v: Float) {
        guard let h = handle, let sym = dlsym(h, "DisplayServicesSetBrightness") else { return }
        _ = unsafeBitCast(sym, to: SetFn.self)(displayID, max(0, min(1, v)))
    }
}

// MARK: Sistem durumu

struct BatteryInfo: Equatable {
    var level: Int
    var isCharging: Bool
    var onAC: Bool
    var symbol: String {
        if isCharging { return "battery.100percent.bolt" }
        switch level {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

final class SystemStats: ObservableObject {
    static let shared = SystemStats()
    @Published private(set) var cpu: Double = 0
    @Published private(set) var memUsedGB: Double = 0
    @Published private(set) var memTotalGB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    @Published private(set) var battery: BatteryInfo?
    private var prevTicks: (UInt32, UInt32, UInt32, UInt32)?
    private var timer: Timer?

    func start() {
        update()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.update() }
    }

    private func update() {
        if let c = cpuUsage() { cpu = c }
        memUsedGB = memoryUsed()
        let newBattery = readBattery()
        if let nb = newBattery, let old = battery, nb.onAC && !old.onAC {
            NotchViewModel.shared.peek("Şarj oluyor · %\(nb.level)", icon: "bolt.fill", tint: .green)
        }
        battery = newBattery
    }

    private func cpuUsage() -> Double? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        let now = (t.0, t.1, t.2, t.3) // user, system, idle, nice
        defer { prevTicks = now }
        guard let p = prevTicks else { return nil }
        let user = Double(now.0 &- p.0), sys = Double(now.1 &- p.1), idle = Double(now.2 &- p.2), nice = Double(now.3 &- p.3)
        let total = user + sys + idle + nice
        return total > 0 ? (user + sys + nice) / total * 100 : nil
    }

    private func memoryUsed() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return 0 }
        let page = Double(vm_kernel_page_size)
        let used = Double(stats.internal_page_count - stats.purgeable_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
        return used * page / 1_073_741_824
    }

    private func readBattery() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            return BatteryInfo(level: max > 0 ? cur * 100 / max : cur,
                               isCharging: d[kIOPSIsChargingKey] as? Bool ?? false,
                               onAC: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}

// MARK: Hızlı sistem işlemleri

final class SystemActions: ObservableObject {
    static let shared = SystemActions()
    @Published private(set) var isDark = false
    @Published private(set) var desktopIconsVisible = true

    func refresh() {
        isDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
            || NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        Shell.runAsync("defaults read com.apple.finder CreateDesktop") { out in
            self.desktopIconsVisible = !out.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("0")
                && out.trimmingCharacters(in: .whitespacesAndNewlines) != "false"
        }
    }

    func toggleDarkMode() {
        isDark.toggle()
        Shell.appleScriptAsync("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode") { r in
            if r == nil {
                NotchViewModel.shared.peek("Otomasyon izni gerekli", icon: "exclamationmark.triangle.fill", tint: .orange) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.refresh() }
        }
    }

    func toggleDesktopIcons() {
        let next = !desktopIconsVisible
        desktopIconsVisible = next
        Shell.runAsync("defaults write com.apple.finder CreateDesktop -bool \(next) && killall Finder")
    }

    func openFocusSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension")!)
    }

    func sleepDisplay() {
        NotchViewModel.shared.close()
        Shell.runAsync("pmset displaysleepnow")
    }

    func openActivityMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }
}
