import ActivityKit
import SwiftUI
import VoxlueActivity
import WidgetKit

/// 计时由系统渲染。进程中断或录音不再前进时，过期卡片不再宣称仍在录音。
struct RecordingLiveActivity: Widget {
    private typealias Context = ActivityViewContext<RecordingActivityAttributes>

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            HStack {
                label(context)
                Spacer()
                timer(context).multilineTextAlignment(.trailing)
            }
            .padding()
            .foregroundStyle(.white)
            .activityBackgroundTint(.black)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { label(context) }
                DynamicIslandExpandedRegion(.trailing) { timer(context) }
            } compactLeading: {
                icon(context)
            } compactTrailing: {
                if context.isStale {
                    Text("待确认").font(.caption2)
                } else {
                    timer(context).font(.caption2).frame(width: 48)
                }
            } minimal: {
                icon(context)
            }
        }
    }

    private func label(_ context: Context) -> some View {
        Label {
            Text(context.isStale ? "录音状态待确认" : "录音时长")
        } icon: { icon(context) }
    }

    private func icon(_ context: Context) -> some View {
        Image(systemName: context.isStale ? "questionmark.circle" : "waveform")
            .foregroundStyle(.orange)
    }

    @ViewBuilder
    private func timer(_ context: Context) -> some View {
        if !context.isStale {
            // 系统可能延迟投递 stale 事件，因此计时文本本身也必须有结束时间。
            let start = context.attributes.startedAt
            Text(timerInterval: start...max(start, context.state.validUntil), countsDown: false)
                .monospacedDigit()
        }
    }
}
