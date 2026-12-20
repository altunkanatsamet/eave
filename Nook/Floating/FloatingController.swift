import AppKit
import Combine
import SwiftUI

/// Yüzen butonun hangi tarafta olduğunu ve panelin nereden açılacağını tutar.
final class FloatingState: ObservableObject {
    static let shared = FloatingState()
    /// Buton ekranın sağ yarısındaysa panel sola doğru açılır.
    @Published var onRight = true
    @Published var isDragging = false
    var anchor: UnitPoint { onRight ? .trailing : .leading }
}

/// AssistiveTouch benzeri mod: ekranda sürüklenebilen, kenara yapışan bir buton.
/// Dokununca çentikteki panelin aynısı butonun yanında açılır.
final class FloatingController {
    static let buttonSize: CGFloat = 58
    private static let margin: CGFloat = 8
    private static let shadowPad: CGFloat = 40
    private static let peekSize = CGSize(width: 340, height: 44)

    private let buttonPanel = NotchPanel()
    private let expandedPanel = NotchPanel()
    private let peekPanel = NotchPanel()
    private let vm = NotchViewModel.shared
    private let settings = SettingsStore.shared
    private let state = FloatingState.shared
    private var bag = Set<AnyCancellable>()
    private var monitors: [Any] = []
    private var dragStartMouse: NSPoint?
    private var dragStartOrigin: NSPoint?
    private var hideWork: DispatchWorkItem?

    init() {
        let pad = Self.shadowPad
        buttonPanel.contentView = host(FloatingButtonView(controller: self))
        buttonPanel.ignoresMouseEvents = false
        buttonPanel.setContentSize(NSSize(width: Self.buttonSize + pad, height: Self.buttonSize + pad))

        expandedPanel.contentView = host(FloatingExpandedView())
        expandedPanel.ignoresMouseEvents = false
        let s = vm.floatingSize
        expandedPanel.setContentSize(NSSize(width: s.width + pad * 2, height: s.height + pad * 2))

        peekPanel.contentView = host(FloatingPeekView())
        peekPanel.ignoresMouseEvents = true
        peekPanel.setContentSize(Self.peekSize)

        settings.$mode
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in self?.apply(mode) }
            .store(in: &bag)
        vm.$isOpen
            .receive(on: RunLoop.main)
            .sink { [weak self] open in self?.setExpanded(open) }
            .store(in: &bag)
        vm.$peek
            .receive(on: RunLoop.main)
            .sink { [weak self] peek in self?.showPeek(peek != nil) }
            .store(in: &bag)

        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            guard let self, self.settings.mode == .floating, self.vm.isOpen, !self.vm.isPinned else { return }
            let loc = NSEvent.mouseLocation
            if !self.expandedPanel.frame.contains(loc) && !self.buttonPanel.frame.contains(loc) { self.vm.close() }
        }) { monitors.append(m) }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.snapToEdge(animated: false) }
    }

    deinit { monitors.forEach { NSEvent.removeMonitor($0) } }

    private func host<V: View>(_ view: V) -> NSView {
        let h = NSHostingView(rootView: view)
        h.sizingOptions = []
        return h
    }

    private var screen: NSScreen? { buttonPanel.screen ?? NSScreen.main ?? NSScreen.screens.first }

    // MARK: Mod

    private func apply(_ mode: DisplayMode) {
        if mode == .floating {
            placeInitially()
            buttonPanel.orderFrontRegardless()
        } else {
            buttonPanel.orderOut(nil)
            expandedPanel.orderOut(nil)
            peekPanel.orderOut(nil)
        }
    }

    private func placeInitially() {
        guard let vf = screen?.visibleFrame else { return }
        let pad = Self.shadowPad / 2
        let origin = settings.floatingOrigin ?? NSPoint(x: vf.maxX - Self.buttonSize - Self.margin - pad,
                                                         y: vf.minY + vf.height * 0.55)
        buttonPanel.setFrameOrigin(origin)
        snapToEdge(animated: false)
    }

    // MARK: Sürükleme

    func dragChanged() {
        let mouse = NSEvent.mouseLocation
        if dragStartMouse == nil {
            dragStartMouse = mouse
            dragStartOrigin = buttonPanel.frame.origin
            return
        }
        guard let sm = dragStartMouse, let so = dragStartOrigin else { return }
        let dx = mouse.x - sm.x, dy = mouse.y - sm.y
        if !state.isDragging && hypot(dx, dy) > 4 {
            state.isDragging = true
            if vm.isOpen { vm.close() }
        }
        if state.isDragging {
            buttonPanel.setFrameOrigin(NSPoint(x: so.x + dx, y: so.y + dy))
        }
    }

    func dragEnded() {
        defer { dragStartMouse = nil; dragStartOrigin = nil }
        if state.isDragging {
            state.isDragging = false
            snapToEdge(animated: true)
        } else {
            vm.toggle()
        }
    }

    private func snapToEdge(animated: Bool) {
        guard settings.mode == .floating, let vf = screen?.visibleFrame else { return }
        let f = buttonPanel.frame
        let pad = Self.shadowPad / 2
        let onRight = f.midX > vf.midX
        let x = onRight ? vf.maxX - Self.buttonSize - Self.margin - pad : vf.minX + Self.margin - pad
        let y = min(max(f.minY, vf.minY + Self.margin - pad), vf.maxY - Self.buttonSize - Self.margin - pad)
        let target = NSRect(x: x, y: y, width: f.width, height: f.height)
        state.onRight = onRight
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.32
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.3, 0.4, 1)
                buttonPanel.animator().setFrame(target, display: true)
            }
        } else {
            buttonPanel.setFrame(target, display: true)
        }
        settings.floatingOrigin = target.origin
    }

    // MARK: Panel

    private var buttonRect: NSRect { buttonPanel.frame.insetBy(dx: Self.shadowPad / 2, dy: Self.shadowPad / 2) }

    private func setExpanded(_ open: Bool) {
        guard settings.mode == .floating else { return }
        hideWork?.cancel()
        if open {
            guard let vf = screen?.visibleFrame else { return }
            let s = vm.floatingSize
            let pad = Self.shadowPad
            let b = buttonRect
            state.onRight = b.midX > vf.midX
            var x = state.onRight ? b.minX - 12 - s.width : b.maxX + 12
            x = min(max(x, vf.minX + 4), vf.maxX - s.width - 4)
            var y = b.midY - s.height / 2
            y = min(max(y, vf.minY + 4), vf.maxY - s.height - 4)
            expandedPanel.setFrame(NSRect(x: x - pad, y: y - pad, width: s.width + pad * 2, height: s.height + pad * 2), display: true)
            expandedPanel.orderFrontRegardless()
            peekPanel.orderOut(nil)
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.vm.isOpen else { return }
                self.expandedPanel.orderOut(nil)
            }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    private func showPeek(_ show: Bool) {
        guard settings.mode == .floating else { return }
        guard show, !vm.isOpen else { peekPanel.orderOut(nil); return }
        let b = buttonRect
        let s = Self.peekSize
        let x = state.onRight ? b.minX - 10 - s.width : b.maxX + 10
        peekPanel.setFrame(NSRect(x: x, y: b.midY - s.height / 2, width: s.width, height: s.height), display: true)
        peekPanel.orderFrontRegardless()
    }
}
