import CloudKit
import Foundation
import SwiftData
import VoxlueData

/// 每个圈单用一个自建共享区。SwiftData 私有镜像区保持私有，系统分配的记录名不参与寻址。
@MainActor
public final class CircleService: CircleServicing {
    let modelContext: ModelContext
    let cloudKitContainerID: String
    var container: CKContainer { CKContainer(identifier: cloudKitContainerID) }

    public init(
        modelContext: ModelContext,
        cloudKitContainerID: String = VoxlueModelContainer.cloudKitContainerID
    ) {
        self.modelContext = modelContext
        self.cloudKitContainerID = cloudKitContainerID
    }

    public func createCircle(name: String) async throws -> Circle {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CircleServiceError.emptyCircleName }
        let owner = try await currentUserRecordName()
        let circle = Circle(name: trimmed, ownerID: owner)
        circle.members = [CircleMember(name: "我", userRecordID: owner, role: .owner)]
        modelContext.insert(circle)
        try modelContext.save()
        return circle
    }

    public func makeInvitation(for circle: Circle) async throws -> ShareInvitation {
        let user = try await currentUserRecordName()
        guard circle.ownerID == user else { throw CircleServiceError.ownerRequired }
        let database = container.privateCloudDatabase
        let zoneID = Self.zoneID(for: circle, user: user)
        let share: CKShare
        do {
            if let existing = try await Self.share(in: database, zone: zoneID) {
                share = existing
            } else {
                let zone = try await database.save(CKRecordZone(zoneID: zoneID))
                let draft = CKShare(recordZoneID: zone.zoneID)
                draft[CKShare.SystemFieldKey.title] = circle.name as CKRecordValue
                draft.publicPermission = .none
                guard let saved = try await database.save(draft) as? CKShare else {
                    throw CircleServiceError.cloudKitUnavailable
                }
                share = saved
            }
        } catch {
            throw CircleServiceError.cloudKitUnavailable
        }
        guard let url = share.url else { throw CircleServiceError.cloudKitUnavailable }
        return ShareInvitation(url: url, privateShare: .init(share: share, container: container))
    }

    public func acceptShare(from url: URL) async throws {
        guard FakeCircleServicing.looksLikeShareURL(url) else { throw CircleServiceError.invalidInvitationURL }
        let metadata: CKShare.Metadata
        do {
            metadata = try await container.shareMetadata(for: url)
        } catch {
            throw Self.invitationError(error)
        }
        try await acceptShare(metadata)
    }

    /// 直接使用系统送达的元数据，冷启动和已打开应用共用同一条接受路径。
    public func acceptShare(_ metadata: CKShare.Metadata) async throws {
        guard metadata.containerIdentifier == cloudKitContainerID,
              let id = Self.circleID(in: metadata.share.recordID.zoneID),
              metadata.hierarchicalRootRecordID == nil,
              metadata.participantStatus == .pending || metadata.participantStatus == .accepted
        else { throw CircleServiceError.invalidInvitationURL }

        let share: CKShare
        do {
            if metadata.participantStatus == .accepted {
                share = metadata.share
            } else {
                share = try await container.accept(metadata)
            }
        } catch {
            throw Self.invitationError(error)
        }
        let user = try await currentUserRecordName()
        let owner = share.currentUserParticipant?.role == .owner ? user : share.recordID.zoneID.ownerName
        guard let title = share[CKShare.SystemFieldKey.title] as? String else {
            throw CircleServiceError.invalidInvitationURL
        }
        let matches = try modelContext.fetch(FetchDescriptor<Circle>(predicate: #Predicate { $0.id == id }))
        let circle: Circle
        if let existing = matches.first {
            guard existing.ownerID == owner else { throw CircleServiceError.invalidInvitationURL }
            circle = existing
        } else {
            circle = Circle(id: id, name: title, ownerID: owner, createdAt: share.creationDate ?? Date())
            modelContext.insert(circle)
        }
        try refreshMembers(in: circle, share: share, user: user)
    }

    public func circles() async throws -> [Circle] {
        try modelContext.fetch(FetchDescriptor<Circle>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
    }

    func currentUserRecordName() async throws -> String {
        do { return try await container.userRecordID().recordName }
        catch { throw CircleServiceError.cloudKitUnavailable }
    }

    static func zoneID(for circle: Circle, user: String) -> CKRecordZone.ID {
        CKRecordZone.ID(zoneName: "VoxlueCircle-" + circle.id.uuidString,
                        ownerName: circle.ownerID == user ? CKCurrentUserDefaultName : circle.ownerID)
    }

    static func circleID(in zone: CKRecordZone.ID) -> UUID? {
        let prefix = "VoxlueCircle-"
        guard zone.zoneName.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(zone.zoneName.dropFirst(prefix.count)))
    }

    static func share(in database: CKDatabase, zone: CKRecordZone.ID) async throws -> CKShare? {
        let recordZone: CKRecordZone
        do { recordZone = try await database.recordZone(for: zone) }
        catch let error as CKError where error.code == .zoneNotFound || error.code == .unknownItem { return nil }
        guard let ref = recordZone.share else { return nil }
        guard let share = try await database.record(for: ref.recordID) as? CKShare else {
            throw CircleServiceError.cloudKitUnavailable
        }
        return share
    }

    func refreshMembers(in circle: Circle, share: CKShare, user: String) throws {
        var prior = circle.members ?? []
        var members: [CircleMember] = []
        for person in share.participants where person.acceptanceStatus == .accepted || person.role == .owner {
            let me = person == share.currentUserParticipant
            guard let id = me ? user : person.userIdentity.userRecordID?.recordName else { continue }
            let role: CircleRole = person.role == .owner ? .owner : .member
            let member: CircleMember
            if let index = prior.firstIndex(where: { $0.userRecordID == id }) {
                member = prior.remove(at: index)
            } else {
                member = CircleMember(userRecordID: id)
            }
            member.role = role
            let name = person.userIdentity.nameComponents?.formatted() ?? ""
            member.name = me ? "我" : (name.isEmpty ? (role == .owner ? "圈主" : "成员") : name)
            members.append(member)
        }
        circle.members = members
        for old in prior { modelContext.delete(old) }
        if let title = share[CKShare.SystemFieldKey.title] as? String { circle.name = title }
        try modelContext.save()
    }

    private static func invitationError(_ error: Error) -> CircleServiceError {
        if let error = error as? CKError, [.unknownItem, .zoneNotFound, .permissionFailure].contains(error.code) {
            return .invalidInvitationURL
        }
        return .cloudKitUnavailable
    }
}
