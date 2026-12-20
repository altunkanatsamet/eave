import SwiftUI

/// Ekranda gezen yuvarlak buton.
struct FloatingButtonView: View {
    let controller: FloatingController
    @ObservedObject private var vm = NotchViewModel.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var state = FloatingState.shared
    @ObservedObject private var projects = ProjectStore.shared
    @ObservedObject private var timer = TimerModel.shared
    @ObservedObject private var screenRec = ScreenRecorder.shared
    @ObservedObject private var camera = CameraRecorder.shared
    @ObservedObject private var nowPlaying = NowPlayingModel.shared
    @State private var hovering = false
    @State private var idle = false
    @State private var idleWork: DispatchWorkItem?

    var body: some View {
        let size = FloatingController.buttonSize
        let skin = settings.skin
        ZStack {
            SkinBackground(skin: skin)
                .clipShape(Circle())
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(skin.isLight ? 0.7 : 0.28), .white.opacity(0.04)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            ring
            glyph
                .foregroundStyle(skin.isLight ? Color.black.opacity(0.75) : Color.white)
        }
        .frame(width: size, height: size)
        .scaleEffect(state.isDragging ? 1.12 : (hovering ? 1.05 : 1))
        .shadow(color: .black.opacity(state.isDragging ? 0.45 : 0.3), radius: state.isDragging ? 14 : 8, y: state.isDragging ? 8 : 4)
        .opacity(idle && !hovering && !vm.isOpen && !state.isDragging ? 0.55 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: state.isDragging)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hovering)
        .animation(.easeInOut(duration: 0.6), value: idle)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { _ in controller.dragChanged() }
                .onEnded { _ in controller.dragEnded(); scheduleIdle() }
        )
        .onHover { h in hovering = h; if h { idle = false } else { scheduleIdle() } }
        .onAppear { scheduleIdle() }
        .help("Eave · sürükle ya da tıkla")
    }

    private func scheduleIdle() {
        idleWork?.cancel()
        idle = false
        let w = DispatchWorkItem { idle = true }
        idleWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }

    @ViewBuilder private var ring: some View {
        let inset: CGFloat = 3
        if screenRec.isRecording || camera.isRecording {
            Circle().inset(by: inset).stroke(Color.red, lineWidth: 2.5)
                .modifier(Pulse())
        } else if timer.isRunning {
            Circle().inset(by: inset).trim(from: 0, to: timer.progress)
                .stroke(Color.orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        } else if projects.runningCount > 0 {
            Circle().inset(by: inset).stroke(Color.green.opacity(0.85), lineWidth: 2)
        }
    }

    @ViewBuilder private var glyph: some View {
        if vm.isOpen {
            Image(systemName: "xmark").font(.system(size: 18, weight: .semibold))
        } else if timer.isRunning {
            Text(timer.remaining.mmss).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
        } else if nowPlaying.track?.isPlaying == true {
            EqualizerBars().scaleEffect(1.3)
        } else {
            // Küçük bir "çentik" işareti
            NotchShape(ear: 3, topRadius: 0, bottomRadius: 5)
                .frame(width: 26, height: 10)
                .overlay(alignment: .top) { Rectangle().frame(width: 26, height: 1.5) }
                .offset(y: -1)
        }
    }
}

private struct Pulse: ViewModifier {
    @State private var on = false
    func body(content: Content) -> some View {
        content.opacity(on ? 0.35 : 1)
            .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { on = true } }
    }
}

/// Butonun yanında açılan panel: çentikteki içeriğin aynısı.
struct FloatingExpandedView: View {
    @ObservedObject private var vm = NotchViewModel.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var state = FloatingState.shared

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let skin = settings.skin
        let shown = vm.isOpen
        ZStack(alignment: .top) {
            if skin == .aurora || skin == .velvet {
                IsolatedLayer { SkinBackground(skin: skin, animated: vm.isOpen) }
            } else {
                SkinBackground(skin: skin, animated: vm.isOpen)
            }
            if settings.accessory == .icicles { IsolatedLayer { Snowfall() } }
            if skin.hasStitch {
                shape.inset(by: 5).stroke(Color(red: 0.80, green: 0.62, blue: 0.42).opacity(0.9),
                                          style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
            }
            if skin.isGlossy { ShineSweep(trigger: vm.isOpen, strength: skin.isLight ? 0.55 : 0.28) }
            OpenNotchView(floating: true)
                .opacity(vm.showContent ? 1 : 0)
                .blur(radius: vm.showContent ? 0 : 6)
        }
        .frame(width: vm.floatingSize.width, height: vm.floatingSize.height)
        .clipShape(shape)
        .overlay { SkinFinish(shape: shape, skin: skin) }
        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
        .scaleEffect(shown ? 1 : 0.4, anchor: state.anchor)
        .opacity(shown ? 1 : 0)
        .animation(settings.animation.animation, value: shown)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, skin.isLight ? .light : .dark)
    }
}

/// Yüzen moddayken bildirimlerin göründüğü küçük balon.
struct FloatingPeekView: View {
    @ObservedObject private var vm = NotchViewModel.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var state = FloatingState.shared

    var body: some View {
        HStack {
            if state.onRight { Spacer(minLength: 0) }
            if let peek = vm.peek {
                HStack(spacing: 7) {
                    Image(systemName: peek.icon).foregroundStyle(peek.tint)
                    Text(peek.text).lineLimit(1)
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(Color.black.opacity(0.85)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
                .foregroundStyle(.white)
                .transition(.scale(scale: 0.6, anchor: state.onRight ? .trailing : .leading).combined(with: .opacity))
            }
            if !state.onRight { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: vm.peek?.id)
    }
}
