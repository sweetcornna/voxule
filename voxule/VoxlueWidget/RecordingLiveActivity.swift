import ActivityKit
import SwiftUI
import VoxlueActivity
import WidgetKit

/// 计时由系统渲染，录音期间不轮询应用，也不传输音频。
struct RecordingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            HStack {
                Label("录音中", systemImage: "waveform")
                Spacer()
                Text(context.attributes.startedAt, style: .timer)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
            }
            .padding()
            .foregroundStyle(.white)
            .activityBackgroundTint(.black)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("录音中", systemImage: "waveform")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.startedAt, style: .timer).monospacedDigit()
                }
            } compactLeading: {
                Image(systemName: "waveform").foregroundStyle(.orange)
            } compactTrailing: {
                Text(context.attributes.startedAt, style: .timer)
                    .monospacedDigit()
                    .font(.caption2)
                    .frame(width: 48)
            } minimal: {
                Image(systemName: "waveform").foregroundStyle(.orange)
            }
        }
    }
}
