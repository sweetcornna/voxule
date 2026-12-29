#if os(iOS)
import ActivityKit
import Foundation
import VoxlueActivity

/// 每次录音单独持有活动编号，停止、取消或关闭录音页时结束本次活动。
@MainActor
public struct RecordingLiveActivity {
    private let id: String

    public init?() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              let activity = try? Activity.request(
                attributes: RecordingActivityAttributes(startedAt: .now),
                // 正在录音时，计时优先于同一应用内已浮现的胶囊。
                content: .init(state: .init(), staleDate: nil, relevanceScore: 1)
              ) else { return nil }
        id = activity.id
    }

    public func end() async {
        if let activity = Self.activity(id: id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    nonisolated private static func activity(id: String) -> Activity<RecordingActivityAttributes>? {
        Activity<RecordingActivityAttributes>.activities.first { $0.id == id }
    }
}
#endif
