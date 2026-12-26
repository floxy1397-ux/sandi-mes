import SwiftUI

// ВРЕМЕННЫЕ ЗАГЛУШКИ 2.7.0 — будут заменены файлами MediaNative/PeopleViews/EditProfileView/CreateViews.
struct NativeMediaContent: View {
    let kind: String; let text: String; let mine: Bool; let token: String?; var onOpenWeb: () -> Void = {}
    var body: some View { EmptyView() }
}
struct VoiceRecorderSheet: View { var onSend: (URL, Int) -> Void; var body: some View { EmptyView() } }
struct StickerPickerSheet: View { var onPick: (String) -> Void; var body: some View { EmptyView() } }
extension AppModel {
    func sendNativePhoto(data: Data, filename: String, mime: String, to target: ChatTarget) async throws -> ChatMessage { throw APIError(message: "stub", status: nil) }
    func sendNativeFile(data: Data, filename: String, mime: String, to target: ChatTarget) async throws -> ChatMessage { throw APIError(message: "stub", status: nil) }
    func sendNativeVoice(fileURL: URL, seconds: Int, to target: ChatTarget) async throws -> ChatMessage { throw APIError(message: "stub", status: nil) }
    func sendNativeSticker(_ emoji: String, to target: ChatTarget) async throws -> ChatMessage { throw APIError(message: "stub", status: nil) }
}
struct ContactsView: View { var body: some View { EmptyView() } }
struct NewChatView: View { var body: some View { EmptyView() } }
struct BlockedView: View { var body: some View { EmptyView() } }
struct AIAssistantView: View { var body: some View { EmptyView() } }
struct NotificationsView: View { var body: some View { EmptyView() } }
struct EditProfileView: View { var body: some View { EmptyView() } }
struct CreateGroupView: View { var body: some View { EmptyView() } }
struct CreateChannelView: View { var body: some View { EmptyView() } }