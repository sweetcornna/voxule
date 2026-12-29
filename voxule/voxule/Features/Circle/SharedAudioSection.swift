import CloudKit
import SwiftUI
import SwiftData
import VoxlueData
import VoxlueServices

/// 圈内声音与本地原件分开显示。只在用户选择时上传或播放，不镜像他人的录音到私有库。
struct SharedAudioSection: View {
    let circle: VoxlueData.Circle
    let service: CircleService
    let revision: Int
    @Environment(\.appEnvironment) private var env
    @State private var sounds: [CircleAudio]?
    @State private var message: String?
    @State private var active: CircleAudio.ID?
    @State private var playback: Task<Void, Never>?
    @State private var busy = false
    @State private var pendingRemoval: CircleAudio?

    private var candidates: [VoxlueData.Capsule] {
        let sent = Set((sounds ?? []).map { $0.id.recordName })
        return (circle.capsules ?? []).filter {
            $0.recipient == .circle && $0.circleID == circle.id && !sent.contains($0.id.uuidString)
        }.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        Section {
            if let sounds {
                ForEach(sounds) { sound in
                    Button {
                        play(sound)
                    } label: {
                        Label(sound.title.isEmpty ? "（无题）" : sound.title,
                              systemImage: active == sound.id && env.player.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .swipeActions {
                        if sound.mine {
                            Button("撤回", role: .destructive) { pendingRemoval = sound }
                        }
                    }
                }
                Menu("选择本圈录音共享给成员", systemImage: "icloud.and.arrow.up") {
                    ForEach(candidates) { capsule in
                        Button(capsule.title.isEmpty ? "（无题）" : capsule.title) {
                            Task { await refresh { try await service.send(capsule, to: circle) } }
                        }
                    }
                }
                .disabled(candidates.isEmpty)
            }
            Button("刷新共享区", systemImage: "arrow.clockwise") {
                Task { await refresh() }
            }
            if let message { Text(message).font(.footnote) }
        } header: {
            Text("成员共享")
        } footer: {
            Text("只共享选中的录音与标题。副本和本机原件独立，向左滑动自己的副本可以撤回。")
        }
        .disabled(busy)
        .task(id: revision) { await refresh() }
        .onDisappear {
            playback?.cancel()
            if active != nil { env.player.pause() }
        }
        .confirmationDialog("从声音圈撤回这份录音？", isPresented: Binding(
            get: { pendingRemoval != nil },
            set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { sound in
            Button("撤回共享副本", role: .destructive) {
                Task { await refresh { try await service.withdraw(sound) } }
            }
        } message: { _ in
            Text("本机原件会保留。")
        }
    }

    private func refresh(_ operation: () async throws -> Void = {}) async {
        busy = true
        defer { busy = false }
        do {
            try await operation()
            sounds = try await service.sharedAudio(in: circle)
            if let active, sounds?.contains(where: { $0.id == active }) != true {
                env.player.pause()
                self.active = nil
            }
            message = sounds == nil ? "圈主发出邀请后即可共享声音。" : nil
        } catch {
            message = "未能同步，请确认网络连接和圈内权限后刷新。"
        }
    }

    private func play(_ sound: CircleAudio) {
        if active == sound.id && env.player.isPlaying {
            env.player.pause()
            return
        }
        playback = Task {
            busy = true
            defer { busy = false }
            do {
                let data = try await service.download(sound)
                try Task.checkCancellation()
                try env.player.load(data)
                active = sound.id
                env.player.play()
                message = nil
            } catch is CancellationError {
                return
            } catch {
                message = "暂时无法播放，请刷新共享区后重试。"
            }
        }
    }
}
