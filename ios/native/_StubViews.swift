import SwiftUI

struct GiftsView: View { var body: some View { Text("Подарки") } }
struct GiftDetailView: View { let giftId: String; var body: some View { Text(giftId) } }
struct GiftRestyleSheet: View { let item: GiftItemDto; var onDone: (GiftItemDto) -> Void; var body: some View { Text("restyle") } }
struct BotsView: View { var body: some View { Text("Боты") } }
struct WebScreen: View { let target: WebTarget; var body: some View { Text(target.title) } }
