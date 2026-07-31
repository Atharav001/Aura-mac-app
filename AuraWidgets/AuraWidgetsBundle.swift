import WidgetKit
import SwiftUI

@main
struct AuraWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodoDesktopWidget()
        PomodoroDesktopWidget()
    }
}
