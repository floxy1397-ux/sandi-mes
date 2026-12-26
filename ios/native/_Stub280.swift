import SwiftUI

// ВРЕМЕННЫЕ ЗАГЛУШКИ 2.8.0 (проверочная сборка); будут заменены файлами агентов.
@MainActor final class CallCenter: ObservableObject {
    static let shared = CallCenter()
    func configure(token: String?, myUsername: String?) {}
    func disconnect() {}
    func startCall(to: String, video: Bool) {}
}
struct CallOverlayHost: View { var body: some View { EmptyView() } }
struct CallsHistoryView: View { var body: some View { EmptyView() } }
struct CircleRecorderSheet: View { var onSend: (URL, Int) -> Void; var body: some View { EmptyView() } }
struct BotStudioView: View { var body: some View { EmptyView() } }
struct BotCommandsSheet: View { let username: String; let title: String; var onSend: (String) -> Void; var body: some View { EmptyView() } }
struct ChannelSearchView: View { var body: some View { EmptyView() } }
struct ChannelPostComposer: View { let channelId: Int64; let channelTitle: String; var body: some View { EmptyView() } }
struct ChannelPostDetailView: View { let channelId: Int64; let postId: Int64; let channelTitle: String; var body: some View { EmptyView() } }
struct Gift3DView: View { let giftId: String; var body: some View { EmptyView() } }
struct DictationSheet: View { var onText: (String) -> Void; var body: some View { EmptyView() } }