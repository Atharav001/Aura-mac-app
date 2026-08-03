import AppKit

enum WindowSpaceMode {
    case allSpaces
    case activeSpaceOnly
}

extension NSWindow {
    /// Applies mutually exclusive Space behavior for Aura panels.
    /// Only one of `.canJoinAllSpaces` or `.moveToActiveSpace` is set; never combined with `.stationary`.
    func applyAuraSpaceBehavior(mode: WindowSpaceMode = .allSpaces, fullScreenAuxiliary: Bool = true) {
        var behavior = NSWindow.CollectionBehavior(rawValue: 0)

        switch mode {
        case .allSpaces:
            behavior.insert(.canJoinAllSpaces)
        case .activeSpaceOnly:
            behavior.insert(.moveToActiveSpace)
        }

        if fullScreenAuxiliary {
            behavior.insert(.fullScreenAuxiliary)
        }

        safelySetCollectionBehavior(behavior)
    }

    private func safelySetCollectionBehavior(_ behavior: NSWindow.CollectionBehavior) {
        let hasAll = behavior.contains(.canJoinAllSpaces)
        let hasActive = behavior.contains(.moveToActiveSpace)

        if hasAll && hasActive {
            Logger.log("Refusing illegal collectionBehavior: canJoinAllSpaces + moveToActiveSpace", category: .warning)
            return
        }

        if behavior.contains(.stationary) && (hasAll || hasActive) {
            Logger.log("Refusing illegal collectionBehavior: stationary combined with space flags", category: .warning)
            return
        }

        collectionBehavior = behavior
    }
}
