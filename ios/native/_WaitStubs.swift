import SwiftUI

// ВРЕМЕННЫЕ ЗАГЛУШКИ для проверочной сборки 2.6.2 (будут заменены файлами SettingsView/SnowOverlay/PeerProfileView).
struct SnowOverlay: View { var body: some View { Color.clear } }
enum PeerTarget: Identifiable, Hashable {
    case user(username: String, title: String)
    case channel(id: Int64, title: String)
    case group(id: Int64, title: String)
    var id: String {
        switch self {
        case .user(let u, _): return "u:" + u
        case .channel(let i, _): return "c:\(i)"
        case .group(let i, _): return "g:\(i)"
        }
    }
}
struct PeerProfileView: View { let target: PeerTarget; var body: some View { Text("profile") } }
struct SettingsView: View { var body: some View { Text("settings") } }