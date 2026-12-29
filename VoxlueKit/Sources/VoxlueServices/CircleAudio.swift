import CloudKit
import Foundation
import VoxlueData

/// 共享区仅存用户主动选择的录音副本。成员列表和声音清单随刷新获取，播放时才下载音频。
public struct CircleAudio: Identifiable, Sendable {
    public let id: CKRecord.ID
    public let title: String
    public let createdAt: Date
    public let mine: Bool

    init?(record: CKRecord, user: String) {
        guard record.recordType == "VoxlueSound",
              let title = record["title"] as? String, let date = record.creationDate else { return nil }
        self.id = record.recordID
        self.title = title
        self.createdAt = date
        let author = record.creatorUserRecordID?.recordName
        self.mine = author == user || author == CKCurrentUserDefaultName
    }
}

extension CircleService {
    private func database(for zone: CKRecordZone.ID) -> CKDatabase {
        zone.ownerName == CKCurrentUserDefaultName ? container.privateCloudDatabase : container.sharedCloudDatabase
    }

    /// nil 表示本圈尚未设置共享。用变更页读取清单，无须在控制台为搜索单设索引。
    public func sharedAudio(in circle: Circle) async throws -> [CircleAudio]? {
        let user = try await currentUserRecordName()
        let zone = Self.zoneID(for: circle, user: user)
        let database = database(for: zone)
        guard let share = try await Self.share(in: database, zone: zone) else { return nil }
        try refreshMembers(in: circle, share: share, user: user)
        var sounds: [CKRecord.ID: CircleAudio] = [:]
        var token: CKServerChangeToken?
        while true {
            let page = try await database.recordZoneChanges(inZoneWith: zone, since: token, desiredKeys: ["title"])
            for (id, result) in page.modificationResultsByID {
                if let sound = CircleAudio(record: try result.get().record, user: user) {
                    sounds[id] = sound
                }
            }
            for deletion in page.deletions { sounds[deletion.recordID] = nil }
            guard page.moreComing else { break }
            token = page.changeToken
        }
        return sounds.values.sorted { $0.createdAt > $1.createdAt }
    }

    /// 仅可选取已经归入当前声音圈的本地录音。锁条件、位置、备注和原始健康数据不进入共享区。
    public func send(_ capsule: Capsule, to circle: Circle) async throws {
        let user = try await currentUserRecordName()
        let zone = Self.zoneID(for: circle, user: user)
        let database = database(for: zone)
        guard try await Self.share(in: database, zone: zone) != nil else {
            throw CircleServiceError.cloudKitUnavailable
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = try Self.audioRecord(for: capsule, zone: zone, file: file)
        _ = try await database.save(record)
    }

    static func audioRecord(for capsule: Capsule, zone: CKRecordZone.ID, file: URL) throws -> CKRecord {
        guard let id = circleID(in: zone), capsule.circleID == id, capsule.recipient == .circle,
              let data = capsule.audioData, !data.isEmpty else { throw CircleServiceError.unavailableAudio }
        try data.write(to: file, options: .atomic)
        let recordID = CKRecord.ID(recordName: capsule.id.uuidString, zoneID: zone)
        let record = CKRecord(recordType: "VoxlueSound", recordID: recordID)
        record["title"] = capsule.title as CKRecordValue
        record["audio"] = CKAsset(fileURL: file)
        return record
    }

    public func download(_ sound: CircleAudio) async throws -> Data {
        let database = database(for: sound.id.zoneID)
        let record = try await database.record(for: sound.id)
        guard let url = (record["audio"] as? CKAsset)?.fileURL else {
            throw CircleServiceError.unavailableAudio
        }
        return try Data(contentsOf: url)
    }

    public func withdraw(_ sound: CircleAudio) async throws {
        guard sound.mine else { throw CircleServiceError.unavailableAudio }
        _ = try await database(for: sound.id.zoneID).deleteRecord(withID: sound.id)
    }
}
