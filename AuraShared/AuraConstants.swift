import Foundation

public enum AuraConstants {
    public static let appGroupID = "group.com.aura.macos"
    // Stable kind so desktop widgets keep receiving timeline reloads.
    public static let todoWidgetKind = "com.aura.macos.widgets.todo"
    public static let pomodoroWidgetKind = "com.aura.macos.widgets.pomodoro"
    public static let dataFileName = "aura_shared.json"
    public static let darwinNotifyName = "com.aura.macos.sharedDataChanged" as CFString

    public enum NotificationName {
        public static let todoDataDidChange = Notification.Name("com.aura.todoDataDidChange")
        public static let pomodoroDataDidChange = Notification.Name("com.aura.pomodoroDataDidChange")
        public static let sharedStoreDidChange = Notification.Name("com.aura.sharedStoreDidChange")
    }
}
