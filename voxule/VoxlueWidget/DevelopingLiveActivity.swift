import ActivityKit
import SwiftUI
import VoxlueActivity
import WidgetKit

/// WidgetKit 远程渲染时不叠加 App 的玻璃材质，也无需加载 App 的自定义字体包。
private struct DevelopingIslandLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(.orange).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 3) {
                Text("这里有一张你洗过一次的相")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                Text(title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .privacySensitive()
            }
        }
    }
}

/// 锁条件满足时显影，点开后由浮现卡推进状态，结束收听后移除。
struct DevelopingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DevelopingActivityAttributes.self) { context in
            DevelopingIslandLabel(title: context.attributes.title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(link(context.attributes))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        DevelopingIslandLabel(title: context.attributes.title)
                        Spacer()
                        phase(context.state)
                    }
                    .padding(.horizontal, 8)
                }
            } compactLeading: {
                Image(systemName: "photo.on.rectangle.angled").foregroundStyle(.orange)
            } compactTrailing: {
                phase(context.state)
            } minimal: {
                Image(systemName: "photo").foregroundStyle(.orange)
            }
            .widgetURL(link(context.attributes))
        }
    }

    private func phase(_ state: DevelopingActivityAttributes.ContentState) -> some View {
        Text(state.developProgress < 1 ? "显影中" : "等你听")
            .font(.caption2)
            .foregroundStyle(.white)
    }

    private func link(_ attributes: DevelopingActivityAttributes) -> URL? {
        URL(string: "voxlue://capsule/\(attributes.capsuleID.uuidString)")
    }
}
