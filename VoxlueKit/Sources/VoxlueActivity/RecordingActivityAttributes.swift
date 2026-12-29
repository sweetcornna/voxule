#if os(iOS)
import ActivityKit
import Foundation

/// 录音时胶囊尚未创建。锁屏只显示计时，不提供尚不存在的详情链接。
public struct RecordingActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public let validUntil: Date

        public init(validUntil: Date) {
            self.validUntil = validUntil
        }
    }

    public let startedAt: Date

    public init(startedAt: Date) {
        self.startedAt = startedAt
    }
}
#endif
