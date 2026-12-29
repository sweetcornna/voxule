import SwiftUI
import WidgetKit

@main
struct VoxlueWidgetBundle: WidgetBundle {
    var body: some Widget {
        DevelopingLiveActivity()
        RecordingLiveActivity()
    }
}
