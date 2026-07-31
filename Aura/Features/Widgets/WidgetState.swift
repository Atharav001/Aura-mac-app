import Observation

@Observable
final class WidgetState {
    var opacity: Double
    var blurIntensity: Double
    var isPinned: Bool
    /// Keeps the panel on every Space like a desktop widget.
    var stickToDesktop: Bool
    var isPresented: Bool

    init() {
        opacity = DataStore.shared.double(for: .defaultOpacity, default: 1.0)
        blurIntensity = DataStore.shared.double(for: .defaultBlur, default: 0.65)
        isPinned = DataStore.shared.bool(for: .defaultPin, default: true)
        stickToDesktop = DataStore.shared.bool(for: .widgetStickToDesktop, default: true)
        isPresented = false
    }
}
