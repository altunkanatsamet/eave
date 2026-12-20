import SwiftUI
import UniformTypeIdentifiers

struct NotchRootView: View {
    @ObservedObject private var vm = NotchViewModel.shared
    @ObservedObject private var settings = SettingsStore.shared
    // Canlı etkinlikler çentik boyutunu etkilediği için gözlemleniyor.
    @ObservedObject private var projects = ProjectStore.shared
    @ObservedObject private var timer = TimerModel.shared
    @ObservedObject private var screenRec = ScreenRecorder.shared
    @ObservedObject private var camera = CameraRecorder.shared
    @ObservedObject private var nowPlaying = NowPlayingModel.shared
    @ObservedObject private var awake = KeepAwake.shared

    var body: some View {
        let size = vm.currentSize
        let p = vm.shapeParams
        let shape = NotchShape(ear: p.ear, topRadius: p.top, bottomRadius: p.bottom)
        let skin = settings.skin

        ZStack(alignment: .top) {
            if skin == .aurora || skin == .velvet {
                IsolatedLayer { SkinBackground(skin: skin, animated: vm.isOpen) }
            } else {
                SkinBackground(skin: skin, animated: vm.isOpen)
            }
            if settings.accessory == .icicles && vm.expandH {
                IsolatedLayer { Snowfall() }.transition(.opacity)
            }
            if skin.hasStitch {
                shape.inset(by: 4.5)
                    .stroke(Color(red: 0.80, green: 0.62, blue: 0.42).opacity(0.9),
                            style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    .shadow(color: .black.opacity(0.6), radius: 0.5, y: 0.8)
            }
            if skin.isGlossy {
                ShineSweep(trigger: vm.isOpen, strength: skin.isLight ? 0.55 : 0.28)
            }
            if vm.isDropTargeted {
                shape.inset(by: 2).stroke(Color.accentColor, lineWidth: 2)
            }
            content
                .padding(.horizontal, p.ear)
        }
        .frame(width: size.width + p.ear * 2, height: size.height)
        .clipShape(shape)
        .background {
            // Gölge sadece sabit bir şekle verilir; süsler oynarken bütün çentiğin gölgesi yeniden hesaplanmaz.
            shape.fill(Color.black).shadow(color: .black.opacity(vm.isOpen ? 0.38 : 0), radius: 22, y: 10)
        }
        .overlay { SkinFinish(shape: shape, skin: skin) }
        .contentShape(shape)
        .overlay(alignment: .top) { laceOverlay(p) }
        .overlay(alignment: .bottom) { bottomAccessory(p) }
        .opacity(vm.isHiddenWhenClosed ? 0 : 1)
        .padding(.top, p.offset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, skin.isLight ? .light : .dark)
        .modifier(NotchDropTarget(enabled: !Self.snapshotMode))
        .onChange(of: vm.isOpen) { _, _ in vm.touch(x: 0, power: 0.9) }
        .onChange(of: vm.peek?.id) { _, new in if new != nil { vm.touch(x: 0, power: 0.7) } }
    }

    /// ImageRenderer AppKit tabanlı bırakma hedeflerini çizemediği için anlık görüntüde kapatılır.
    static var snapshotMode = false

    @ViewBuilder private func laceOverlay(_ p: ShapeParams) -> some View {
        if settings.accessory == .lace {
            let open = vm.expandH
            let base = vm.baseClosedSize
            let closedH = base.height + (vm.peek != nil ? 6 : 18)
            let anim = settings.animation.animation
            TouchReader { field in
                AccessoryClock(field: field) { date in
                    LaceView(band: open ? 9 : 0, tip: open ? 15 : closedH, field: field, date: date)
                }
            }
            .animation(anim, value: open)
            .animation(anim, value: closedH)
            .isolated(margin: EdgeInsets(top: 0, leading: 20, bottom: 30, trailing: 20))
            .frame(width: open ? vm.currentSize.width - 4 : base.width + p.ear * 2 + 30,
                   height: open ? 26 : closedH)
            .offset(y: open ? vm.topBarHeight - 2 : 0)
        }
    }

    @ViewBuilder private func bottomAccessory(_ p: ShapeParams) -> some View {
        let inset = p.ear + max(p.bottom, 6)
        let open = vm.expandH
        let anim = settings.animation.animation
        let room = EdgeInsets(top: 6, leading: 24, bottom: 44, trailing: 24)
        switch settings.accessory {
        case .evilEye:
            let len: CGFloat = open ? 16 : 10
            TouchReader { EvilEyeCharm(field: $0, stringLength: len) }
                .animation(anim, value: open)
                .isolated(margin: room, height: EvilEyeCharm.height(stringLength: len))
                .offset(y: EvilEyeCharm.height(stringLength: len))
        case .icicles:
            TouchReader { IcicleRow(long: open, field: $0) }
                .isolated(margin: room, height: IcicleRow.height)
                .padding(.horizontal, inset)
                .offset(y: IcicleRow.height - 2)
        case .lights:
            TouchReader { [twinkle = vm.isOpen] in StringLights(field: $0, twinkle: twinkle, sag: open ? 6 : 4.5) }
                .isolated(margin: room, height: StringLights.height)
                .padding(.horizontal, inset - 2)
                .offset(y: StringLights.height - 3)
        case .tassels:
            TouchReader { TasselFringe(field: $0) }
                .isolated(margin: room, height: TasselFringe.height)
                .padding(.horizontal, inset + 2)
                .offset(y: TasselFringe.height - 2)
        case .vine:
            TouchReader { FlowerVine(field: $0, hang: open ? 26 : 16) }
                .animation(anim, value: open)
                .isolated(margin: room, height: FlowerVine.height)
                .padding(.horizontal, inset)
                .offset(y: FlowerVine.height - 5)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var content: some View {
        if vm.isOpen || vm.showContent {
            OpenNotchView()
                .opacity(vm.showContent ? 1 : 0)
                .blur(radius: vm.showContent ? 0 : 6)
                .scaleEffect(vm.showContent ? 1 : 0.96, anchor: .top)
        } else {
            ClosedNotchView()
                .contentShape(Rectangle())
                .onTapGesture { vm.open() }
        }
    }
}

private struct NotchDropTarget: ViewModifier {
    let enabled: Bool
    @ObservedObject private var vm = NotchViewModel.shared

    func body(content: Content) -> some View {
        if enabled {
            content.onDrop(of: [.fileURL], isTargeted: $vm.isDropTargeted) { providers in
                FileShelf.shared.add(providers)
                ToolsNavigation.shared.page = .shelf
                vm.show(.tools)
                return true
            }
        } else {
            content
        }
    }
}

// MARK: Kapalı hal

struct ClosedNotchView: View {
    @ObservedObject private var vm = NotchViewModel.shared
    @ObservedObject private var projects = ProjectStore.shared
    @ObservedObject private var timer = TimerModel.shared
    @ObservedObject private var screenRec = ScreenRecorder.shared
    @ObservedObject private var camera = CameraRecorder.shared
    @ObservedObject private var nowPlaying = NowPlayingModel.shared
    @ObservedObject private var awake = KeepAwake.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                left.frame(width: NotchViewModel.wingWidth, alignment: .center)
                Spacer(minLength: 0)
                right.frame(width: NotchViewModel.wingWidth, alignment: .center)
            }
            .frame(height: vm.closedSize.height - (vm.peek != nil ? NotchViewModel.peekHeight : 0))
            .opacity(vm.hasWings ? 1 : 0)

            if let peek = vm.peek {
                Button { peek.action?() } label: {
                    HStack(spacing: 7) {
                        Image(systemName: peek.icon).foregroundStyle(peek.tint)
                        Text(peek.text).lineLimit(1)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: NotchViewModel.peekHeight - 4)
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .foregroundStyle(.primary)
    }

    @ViewBuilder private var left: some View {
        if screenRec.isRecording || camera.isRecording {
            HStack(spacing: 5) {
                PulsingDot(color: .red)
                Text(screenRec.isRecording ? screenRec.elapsed.mmss : camera.elapsed.mmss).monospacedDigit()
            }
        } else if timer.isRunning {
            HStack(spacing: 4) {
                Image(systemName: "timer").foregroundStyle(.orange)
                Text(timer.remaining.mmss).monospacedDigit()
            }
        } else if projects.runningCount > 0 {
            HStack(spacing: 5) {
                PulsingDot(color: .green)
                Text("\(projects.runningCount)")
            }
        }
    }

    @ViewBuilder private var right: some View {
        if let t = nowPlaying.track, t.isPlaying {
            HStack(spacing: 5) {
                ArtworkView(track: t, size: 16)
                EqualizerBars()
            }
        } else if awake.isActive {
            Image(systemName: "cup.and.saucer.fill").foregroundStyle(.brown)
        }
    }
}

// MARK: Açık hal

struct OpenNotchView: View {
    var floating = false
    @ObservedObject private var vm = NotchViewModel.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var stats = SystemStats.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(NotchTab.allCases) { tab in
                        TabButton(tab: tab, selected: vm.tab == tab) {
                            withAnimation(.snappy(duration: 0.22)) { vm.tab = tab }
                        }
                    }
                }
                Spacer(minLength: !floating && vm.screen.hasNotch ? vm.screen.notchSize.width + 24 : 24)
                HStack(spacing: 10) {
                    if let b = stats.battery {
                        HStack(spacing: 3) {
                            Image(systemName: b.symbol)
                            Text("%\(b.level)").monospacedDigit()
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(b.isCharging ? .green : .secondary)
                    }
                    IconButton(symbol: vm.isPinned ? "pin.fill" : "pin", help: "Açık tut") { vm.isPinned.toggle() }
                    IconButton(symbol: "gearshape.fill", help: "Ayarlar") { AppDelegate.shared?.openSettings() }
                }
            }
            .padding(.horizontal, 18)
            .frame(height: floating ? 44 : vm.topBarHeight)

            Group {
                switch vm.tab {
                case .projects: ProjectsTab()
                case .media: MediaTab()
                case .tools: ToolsTab()
                case .system: SystemTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 18)
            .padding(.top, floating ? 6 : 6 + vm.laceExtra)
            .padding(.bottom, 16)
        }
        .frame(width: floating ? vm.floatingSize.width : vm.openSize.width,
               height: floating ? vm.floatingSize.height : vm.openSize.height, alignment: .top)
        .foregroundStyle(.primary)
    }
}

private struct TabButton: View {
    let tab: NotchTab
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: tab.icon).font(.system(size: 11, weight: .semibold))
                if selected { Text(tab.title).font(.system(size: 11, weight: .semibold)).fixedSize() }
            }
            .padding(.horizontal, selected ? 10 : 8)
            .frame(height: 24)
            .background(Capsule().fill(.primary.opacity(selected ? 0.16 : 0)))
            .foregroundStyle(selected ? .primary : .secondary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(tab.title)
    }
}
