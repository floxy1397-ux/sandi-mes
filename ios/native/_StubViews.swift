import SwiftUI

// ВРЕМЕННЫЕ ЗАГЛУШКИ для первой проверочной сборки (будут заменены экранами).
struct GiftsView: View { var body: some View { Text("Подарки") } }
struct GiftDetailView: View { let giftId: String; var body: some View { Text(giftId) } }
struct GiftRestyleSheet: View { let item: GiftItemDto; var onDone: (GiftItemDto) -> Void; var body: some View { Text("restyle") } }
struct ProfileView: View { var body: some View { Text("Профиль") } }
struct BotsView: View { var body: some View { Text("Боты") } }
struct WebScreen: View { let target: WebTarget; var body: some View { Text(target.title) } }