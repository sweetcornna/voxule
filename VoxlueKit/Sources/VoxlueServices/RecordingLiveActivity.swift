#if os(iOS)
import ActivityKit
import Foundation
import VoxlueActivity

/// 每次录音单独持有活动编号，停止、取消或关闭录音页时结束本次活动。
@MainActor
public struct RecordingLiveActivity {
    private let id: String

    // 仅当录音时长仍在增长才刷新有效期。不限制录音时长，也不另起计时器。
    private static var content: ActivityContent<RecordingActivityAttributes.ContentState> {
        let expiry = Date.now.addingTimeInterval(60)
        return ActivityContent(state: .init(validUntil: expiry), staleDate: expiry, relevanceScore: 1)
    }

    public init?() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              let activity = try? Activity.request(
                attributes: RecordingActivityAttributes(startedAt: .now),
                content: Self.content
              ) else { return nil }
        id = activity.id
    }

    public func refresh() async {
        if let activity = Self.activity(id: id) {
            await activity.update(Self.content)
        }
    }

    public func end() async {
        await Self.end(id: id)
    }

    /// 冷启动时音频引擎已经重建，仅结束上次进程遗留的录音，不碰显影活动。
    public static func endInterruptedRecordings() {
        let ids = Activity<RecordingActivityAttributes>.activities.map(\.id)
        Task {
            for id in ids { await end(id: id) }
        }
    }

    nonisolated private static func end(id: String) async {
        if let activity = activity(id: id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    nonisolated private static func activity(id: String) -> Activity<RecordingActivityAttributes>? {
        Activity<RecordingActivityAttributes>.activities.first { $0.id == id }
    }
}
#endif
