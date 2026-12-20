import AppKit
import Carbon
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) weak var shared: AppDelegate?

    private var notchController: NotchWindowController?
    private var floatingController: FloatingController?
    private var statusItem: NSStatusItem?
    private var hotKey: HotKey?
    private var settingsWindow: NSWindow?

    override init() {
        super.init()
        AppDelegate.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        TextureCache.prewarm()
        notchController = NotchWindowController()
        floatingController = FloatingController()
        setupStatusItem()
        hotKey = HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey)) {
            NotchViewModel.shared.toggle()
        }
        ClipboardHistory.shared.start()
        NowPlayingModel.shared.start()
        SystemStats.shared.start()
        CalendarModel.shared.startIfAuthorized()
    }

    func applicationWillTerminate(_ notification: Notification) {
        ProjectStore.shared.stopAllSync()
        KeepAwake.shared.stop()
    }

    // MARK: Menu bar

    /// Logonun menü çubuğu için sade hali: çentik, dantel saçak ve sarkan nazar boncuğu.
    /// Şablon resim olduğu için açık ve koyu menü çubuğunda otomatik renk alır.
    static func menuBarIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            // Çentik
            let notch = NSBezierPath(roundedRect: NSRect(x: 3, y: -4, width: 12, height: 8.5), xRadius: 3, yRadius: 3)
            notch.fill()
            // Fistolu dantel
            for i in 0..<4 {
                NSBezierPath(ovalIn: NSRect(x: 3.6 + CGFloat(i) * 2.8, y: 3.4, width: 2.6, height: 2.6)).fill()
            }
            // İp ve boncuk
            let cord = NSBezierPath()
            cord.move(to: NSPoint(x: 9, y: 6)); cord.line(to: NSPoint(x: 9, y: 9.5))
            cord.lineWidth = 1
            cord.stroke()
            let bead = NSBezierPath(ovalIn: NSRect(x: 5.75, y: 9.5, width: 6.5, height: 6.5))
            bead.lineWidth = 1.4
            bead.stroke()
            NSBezierPath(ovalIn: NSRect(x: 7.9, y: 11.65, width: 2.2, height: 2.2)).fill()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Eave"
        return img
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuBarIcon()
        let menu = NSMenu()
        menu.addItem(withTitle: "Eave'i aç/kapat  (⌥ Space)", action: #selector(toggleNotch), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Ayarlar…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Eave'den çık", action: #selector(quit), keyEquivalent: "q").target = self
        item.menu = menu
        statusItem = item
    }

    @objc private func toggleNotch() { NotchViewModel.shared.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc func openSettings() {
        NotchViewModel.shared.close()
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 660, height: 640),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered, defer: false)
            window.title = "Eave Ayarları"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView())
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
