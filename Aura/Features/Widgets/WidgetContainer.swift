import SwiftUI
import AppKit

struct WidgetContainer<Content: View>: View {
    @State private var viewModel = WidgetState()
    @State private var panelWindow: NSWindow?
    @State private var showControls = false
    @State private var showTimerAttention = false
    @State private var chromeDragOrigin: CGPoint?
    @Environment(\.colorScheme) private var colorScheme

    let content: Content
    var usesAdaptiveScale: Bool
    var designWidth: CGFloat
    var designHeight: CGFloat

    init(
        usesAdaptiveScale: Bool = true,
        designWidth: CGFloat = 260,
        designHeight: CGFloat = 360,
        @ViewBuilder content: () -> Content
    ) {
        self.usesAdaptiveScale = usesAdaptiveScale
        self.designWidth = designWidth
        self.designHeight = designHeight
        self.content = content()
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                chrome
                Group {
                    if usesAdaptiveScale {
                        content
                            .padding(.horizontal, 10)
                            .padding(.bottom, 10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .adaptiveWidgetScale(
                                in: CGSize(width: geo.size.width, height: max(geo.size.height - 40, 1)),
                                designWidth: designWidth,
                                designHeight: designHeight
                            )
                    } else {
                        content
                            .padding(.horizontal, 8)
                            .padding(.bottom, 8)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                }

                if showControls {
                    Divider()
                        .overlay(LiquidGlass.hairline)
                        .padding(.horizontal, 12)

                    controls
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .overlay {
            TimerAttentionOverlay(isActive: $showTimerAttention)
        }
        .background(WindowAccessor { window in
            panelWindow = window
            window?.alphaValue = viewModel.opacity
            if let panel = window as? FloatingPanel {
                panel.setAlwaysOnTop(true)
                panel.level = viewModel.isPinned ? .statusBar : .floating
                applyDesktopStick(to: panel)
            }
        })
        .liquidGlassChrome(
            cornerRadius: 22,
            intensity: max(0.35, viewModel.blurIntensity)
        )
        .onReceive(NotificationCenter.default.publisher(for: TimerAlertService.timerAttentionNotification)) { _ in
            if let window = panelWindow {
                window.alphaValue = max(viewModel.opacity, 0.92)
                window.orderFrontRegardless()
                if let panel = window as? FloatingPanel {
                    panel.setAlwaysOnTop(true)
                }
                let frame = window.frame
                window.setFrame(frame.offsetBy(dx: 6, dy: 0), display: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    window.setFrame(frame.offsetBy(dx: -5, dy: 0), display: true)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    window.setFrame(frame, display: true)
                    window.alphaValue = viewModel.opacity
                }
            }
            showTimerAttention = true
        }
        .onChange(of: viewModel.isPinned) { _, isPinned in
            if let panel = panelWindow as? FloatingPanel {
                panel.level = isPinned ? .statusBar : .floating
                panel.setAlwaysOnTop(true)
            }
        }
        .onChange(of: viewModel.opacity) { _, newOpacity in
            panelWindow?.alphaValue = newOpacity
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: showControls)
    }

    private var chrome: some View {
        HStack(spacing: 8) {
            Button {
                guard let panel = panelWindow as? FloatingPanel else { return }
                PanelManager.shared.closePanel(id: panel.panelID)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(LiquidGlass.secondaryText)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(LiquidGlass.fill))
            }
            .buttonStyle(.plain)
            .help("Close")

            Spacer()

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                    showControls.toggle()
                }
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(showControls ? LiquidGlass.primaryText : LiquidGlass.secondaryText)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(showControls ? LiquidGlass.fillStrong : LiquidGlass.fillSoft)
                    )
            }
            .buttonStyle(.plain)
            .help("Opacity & blur")
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .contentShape(Rectangle())
        // Keep panel draggable after disabling isMovableByWindowBackground for button hits.
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    guard let window = panelWindow else { return }
                    if chromeDragOrigin == nil {
                        chromeDragOrigin = window.frame.origin
                    }
                    guard let start = chromeDragOrigin else { return }
                    window.setFrameOrigin(
                        CGPoint(
                            x: start.x + value.translation.width,
                            y: start.y - value.translation.height
                        )
                    )
                }
                .onEnded { _ in
                    chromeDragOrigin = nil
                }
        )
    }

    private var controls: some View {
        VStack(spacing: 8) {
            controlRow(icon: "eye", label: "Opacity", value: $viewModel.opacity, range: 0.25...1.0)
            controlRow(icon: "circle.dotted", label: "Frost", value: $viewModel.blurIntensity, range: 0.0...1.0)

            Text("Drag edges or corners to resize")
                .font(.system(size: 8))
                .foregroundStyle(LiquidGlass.tertiaryText)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                viewModel.isPinned.toggle()
            } label: {
                controlChip(
                    icon: viewModel.isPinned ? "pin.fill" : "pin",
                    title: viewModel.isPinned ? "Pinned on top" : "Pin above windows",
                    active: viewModel.isPinned
                )
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                viewModel.stickToDesktop.toggle()
                if let panel = panelWindow as? FloatingPanel {
                    applyDesktopStick(to: panel)
                }
            } label: {
                controlChip(
                    icon: viewModel.stickToDesktop ? "rectangle.on.rectangle.angled" : "macwindow",
                    title: viewModel.stickToDesktop ? "On all Desktops" : "This Desktop only",
                    active: viewModel.stickToDesktop
                )
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func controlChip(icon: String, title: String, active: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(title)
                .font(.system(size: 10, weight: .regular))
        }
        .foregroundStyle(active ? Color(red: 0.25, green: 0.55, blue: 1.0) : LiquidGlass.secondaryText)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(active ? Color(red: 0.3, green: 0.55, blue: 1.0).opacity(0.14) : LiquidGlass.fillSoft)
        )
    }

    private func applyDesktopStick(to panel: FloatingPanel) {
        panel.applyAuraSpaceBehavior(
            mode: viewModel.stickToDesktop ? .allSpaces : .activeSpaceOnly
        )
    }

    private func controlRow(icon: String, label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(LiquidGlass.tertiaryText)
                .frame(width: 14)

            Text(label)
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(LiquidGlass.secondaryText)
                .frame(width: 44, alignment: .leading)

            Slider(value: value, in: range)
                .tint(Color(red: 0.35, green: 0.55, blue: 1.0).opacity(0.7))
                .controlSize(.small)

            Text(String(format: "%.0f%%", value.wrappedValue * 100))
                .font(.system(size: 9, weight: .regular, design: .monospaced))
                .foregroundStyle(LiquidGlass.tertiaryText)
                .frame(width: 36, alignment: .trailing)
        }
    }
}

struct WindowAccessor: NSViewRepresentable {
    let callback: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [callback] in
            callback(view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { [callback] in
            callback(nsView.window)
        }
    }
}
