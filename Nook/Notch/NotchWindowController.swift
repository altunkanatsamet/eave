import AppKit
import SwiftUI

final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Ekranın üstüne oturan şeffaf panel. Fare çentiğin üstünde değilken
/// tıklamalar alttaki uygulamalara geçer.
final class NotchWindowController {
    static let canvas = CGSize(width: 760, height: 440)

    private let panel = NotchPanel()
    private let vm = NotchViewModel.shared
    private var monitors: [Any] = []
    private var openWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?

    init() {
        let host = NSHostingView(rootView: NotchRootView())
        host.sizingOptions = []
        panel.contentView = host
        reposition()
        panel.orderFrontRegardless()
        installMonitors()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.reposition() }
    }

    deinit { monitors.forEach { NSEvent.removeMonitor($0) } }

    private func targetScreen() -> NSScreen? {
        NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func reposition() {
        guard let screen = targetScreen() else { return }
        vm.screen = ScreenNotchInfo.from(screen)
        let c = Self.canvas
        let frame = NSRect(x: screen.frame.midX - c.width / 2, y: screen.frame.maxY - c.height,
                           width: c.width, height: c.height)
        panel.setFrame(frame, display: true)
    }

    private func hitRect() -> NSRect {
        let s = vm.hitSize
        let f = panel.frame
        // Üst kenarı biraz taşır: imleç ekranın en üstündeyken de yakalansın.
        return NSRect(x: f.midX - s.width / 2, y: f.maxY - s.height, width: s.width, height: s.height + 4)
    }

    private func installMonitors() {
        let moveMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: moveMask, handler: { [weak self] e in
            self?.handleMouse(dragging: e.type == .leftMouseDragged)
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: moveMask, handler: { [weak self] e in
            self?.handleMouse(dragging: e.type == .leftMouseDragged)
            return e
        }) { monitors.append(l) }
        if let c = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, self.vm.isOpen, self.vm.settings.mode == .notch else { return }
            if !self.hitRect().contains(NSEvent.mouseLocation) { self.vm.close() }
        }) { monitors.append(c) }
    }

    private var lastTouch: (x: CGFloat, time: Date)?
    private var wasTouchingAccessory = false

    /// Fare süse değdiğinde dokunuş üretir. Fare süsün üzerinde gezinirken de
    /// seyrek aralıklarla (en fazla saniyede ~4) yeni dokunuşlar gönderir.
    private func handleAccessoryTouch() {
        let acc = vm.settings.accessory
        guard acc != .none, !vm.isHiddenWhenClosed else { wasTouchingAccessory = false; return }
        let m = NSEvent.mouseLocation
        let f = panel.frame
        let x = m.x - f.midX
        let y = f.maxY - m.y
        let s = vm.currentSize
        let halfW = s.width / 2 + 22
        var inZone = false
        if abs(x) < halfW {
            if vm.isOpen {
                let bottom = s.height - 16 ... s.height + acc.hang
                let laceBand = vm.topBarHeight - 6 ... vm.topBarHeight + 30
                inZone = bottom.contains(y) || (acc == .lace && laceBand.contains(y))
            } else {
                inZone = y < s.height + acc.hang + (acc == .lace ? 14 : 0)
            }
        }
        defer { wasTouchingAccessory = inZone }
        guard inZone else { return }
        let now = Date()
        if !wasTouchingAccessory {
            vm.touch(x: x, power: 1)
            lastTouch = (x, now)
        } else if let l = lastTouch, abs(x - l.x) > 34, now.timeIntervalSince(l.time) > 0.24 {
            vm.touch(x: x, power: 0.55)
            lastTouch = (x, now)
        }
    }

    private func handleMouse(dragging: Bool) {
        guard vm.settings.mode == .notch else { panel.ignoresMouseEvents = true; return }
        handleAccessoryTouch()
        let inside = hitRect().contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !inside

        if inside {
            closeWork?.cancel()
            closeWork = nil
            guard !vm.isOpen, openWork == nil else { return }
            guard vm.settings.openOnHover || dragging else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.openWork = nil
                if self.hitRect().contains(NSEvent.mouseLocation) {
                    if dragging { self.vm.tab = .tools; ToolsNavigation.shared.page = .shelf }
                    self.vm.open()
                }
            }
            openWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (dragging ? 0.05 : vm.settings.hoverDelay), execute: work)
        } else {
            openWork?.cancel()
            openWork = nil
            guard vm.isOpen, !vm.isPinned, closeWork == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.closeWork = nil
                if !self.hitRect().contains(NSEvent.mouseLocation) && !self.vm.isPinned { self.vm.close() }
            }
            closeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }
}
