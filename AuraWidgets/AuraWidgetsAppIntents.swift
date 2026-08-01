import AppIntents

/// Exports widget App Intents so macOS can run them from desktop widget taps.
struct AuraWidgetsAppIntents: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] = []
}
