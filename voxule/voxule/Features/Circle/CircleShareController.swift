import CloudKit
import SwiftUI
import UIKit
import VoxlueServices

/// 私有链接不能给收件人授权。用 iCloud 的系统面板选择受邀账号并管理成员。
struct CircleShareController: UIViewControllerRepresentable {
    let invitation: PrivateCircleShare
    let title: String
    let failed: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(title: title, failed: failed)
    }

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: invitation.share, container: invitation.container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite]
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UICloudSharingController, context: Context) {}

    final class Coordinator: NSObject, UICloudSharingControllerDelegate {
        let title: String
        let failed: () -> Void

        init(title: String, failed: @escaping () -> Void) {
            self.title = title
            self.failed = failed
        }

        func itemTitle(for csc: UICloudSharingController) -> String? { title }

        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
            failed()
        }
    }
}

/// 系统可能在 SwiftUI 根视图出现前就交付邀请。
@MainActor
@Observable
final class CircleShareInbox {
    static let shared = CircleShareInbox()
    var metadata: CKShare.Metadata?
}

final class CircleApplicationDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = CircleSceneDelegate.self
        return config
    }
}

final class CircleSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            CircleShareInbox.shared.metadata = metadata
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        CircleShareInbox.shared.metadata = metadata
    }
}
