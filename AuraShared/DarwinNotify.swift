import Foundation

public enum DarwinNotify {
    /// Observes a Darwin notification and invokes `handler` on the given queue.
    /// Returns a token that must be retained for the lifetime of the subscription.
    public static func observe(_ name: CFString, queue: OperationQueue = .main, handler: @escaping () -> Void) -> NSObjectProtocol {
        let token = ObserverToken(name: name, handler: handler, queue: queue)
        return token
    }
}

private final class ObserverToken: NSObject {
    private let observerKey: NSString
    private var ncToken: NSObjectProtocol?

    init(name: CFString, handler: @escaping () -> Void, queue: OperationQueue) {
        observerKey = UUID().uuidString as NSString
        super.init()

        let center = CFNotificationCenterGetDarwinNotifyCenter()

        CFNotificationCenterAddObserver(
            center,
            Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let token = Unmanaged<ObserverToken>.fromOpaque(observer).takeUnretainedValue()
                NotificationCenter.default.post(
                    name: Notification.Name(token.observerKey as String),
                    object: nil
                )
            },
            name,
            nil,
            .deliverImmediately
        )

        ncToken = NotificationCenter.default.addObserver(
            forName: Notification.Name(observerKey as String),
            object: nil,
            queue: queue
        ) { _ in
            handler()
        }
    }

    deinit {
        if let ncToken {
            NotificationCenter.default.removeObserver(ncToken)
        }
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            nil,
            nil
        )
    }
}
