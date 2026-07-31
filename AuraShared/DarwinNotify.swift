import Foundation

public enum DarwinNotify {
    public static func observe(_ name: CFString, queue: OperationQueue = .main, handler: @escaping () -> Void) -> NSObjectProtocol {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = UUID().uuidString as NSString

        CFNotificationCenterAddObserver(
            center,
            Unmanaged.passUnretained(observer).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let key = Unmanaged<NSString>.fromOpaque(observer).takeUnretainedValue() as String
                NotificationCenter.default.post(name: Notification.Name(key), object: nil)
            },
            name,
            nil,
            .deliverImmediately
        )

        let token = NotificationCenter.default.addObserver(
            forName: Notification.Name(observer as String),
            object: nil,
            queue: queue
        ) { _ in
            handler()
        }
        return token
    }
}
