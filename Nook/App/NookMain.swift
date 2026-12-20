import AppKit

@main
enum NookMain {
    /// Uygulamanın eski adı Nook'tu (app.nook.demo). Ayarlar ve proje listesi bir kez yeni kimliğe kopyalanır.
    static func migrateFromNook() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "migratedFromNook"),
              let old = d.persistentDomain(forName: "app.nook.demo"), !old.isEmpty else { return }
        for (k, v) in old where d.object(forKey: k) == nil { d.set(v, forKey: k) }
        d.set(true, forKey: "migratedFromNook")
    }

    @MainActor static func main() {
        migrateFromNook()
        let app = NSApplication.shared
        #if DEBUG
        if Snapshot.runIfRequested() || Snapshot.runProjectSelfTest() || Snapshot.runCameraSelfTest() || Snapshot.runDetect() || Snapshot.runStress() || Snapshot.runBench() { return }
        #endif
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
