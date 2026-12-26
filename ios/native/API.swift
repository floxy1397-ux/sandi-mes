import Foundation

// MARK: - Ошибки и транспорт

struct APIError: LocalizedError {
    let message: String
    let status: Int?
    var errorDescription: String? { message }
}

enum API {
    static let base = SandiConfig.server

    private static func buildRequest(_ method: String, _ path: String, body: [String: Any]?, token: String?) -> URLRequest {
        var req = URLRequest(url: URL(string: base + path)!)
        req.httpMethod = method
        req.timeoutInterval = 28
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("1", forHTTPHeaderField: "ngrok-skip-browser-warning")
        req.setValue("SandiIOS/" + SandiConfig.appVersion, forHTTPHeaderField: "User-Agent")
        if let token, !token.isEmpty { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        }
        return req
    }

    private static func errorMessage(_ data: Data, status: Int) -> String {
        if let s = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String, !s.isEmpty { return s }
        if let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for k in ["error", "message", "detail", "title"] {
                if let s = d[k] as? String, !s.isEmpty { return s }
            }
        }
        if let s = String(data: data, encoding: .utf8), !s.isEmpty, s.count < 300, !s.hasPrefix("<") { return s }
        switch status {
        case 401: return "Сессия истекла — войдите снова"
        case 402: return "Не хватает scoins"
        case 403: return "Доступ запрещён"
        case 404: return "Не найдено"
        case 429: return "Слишком часто — попробуйте чуть позже"
        default: return "Ошибка сервера (\(status))"
        }
    }

    static func request<T: Decodable>(_ method: String, _ path: String, body: [String: Any]? = nil, token: String? = nil, as type: T.Type = T.self) async throws -> T {
        let req = buildRequest(method, path, body: body, token: token)
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError(message: "Нет связи с сервером Sandi. Проверьте интернет и попробуйте ещё раз.", status: nil)
        }
        let data = result.0
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw APIError(message: errorMessage(data, status: status), status: status)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError(message: "Сервер вернул неожиданный ответ (код \(status))", status: status)
        }
    }

    static func requestVoid(_ method: String, _ path: String, body: [String: Any]? = nil, token: String? = nil) async throws {
        let req = buildRequest(method, path, body: body, token: token)
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError(message: "Нет связи с сервером Sandi.", status: nil)
        }
        let data = result.0
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw APIError(message: errorMessage(data, status: status), status: status)
        }
    }

    static func pathEncoded(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? s
    }
}

// MARK: - Модели

struct AuthResponse: Decodable {
    let token: String
    let hasUsername: Bool?
    let hasPassword: Bool?
    let expiresAt: String?
}

struct Me: Decodable {
    let email: String
    let username: String?
    let hasPassword: Bool?
    let avatar: String?
    let displayGifts: String?
    let displayGiftIds: String?
}

struct ChatItem: Decodable, Identifiable {
    let username: String
    let lastText: String
    let lastKind: String
    let lastAt: String
    let unread: Int
    let online: Bool
    let lastSeen: String?
    let lastFromMe: Bool
    let avatar: String?
    let displayGifts: String?
    let displayGiftIds: String?
    let blocked: Bool?
    let blockedBy: Bool?
    let isBot: Bool?
    var id: String { username }
}

struct GroupItem: Decodable, Identifiable {
    let id: Int64
    let title: String
    let members: Int
    let lastText: String?
    let lastKind: String?
    let lastFrom: String?
    let lastAt: String
    let unread: Int
}

struct ChannelItem: Decodable, Identifiable {
    let id: Int64
    let title: String
    let avatar: String?
    let username: String?
    let subscribers: Int
    let lastText: String?
    let lastKind: String?
    let lastAt: String
    let unread: Int
    let role: String
    let muted: Bool
}

struct MsgItem: Decodable, Identifiable {
    let id: Int64
    let from: String
    let to: String
    let text: String
    let kind: String
    let sentAt: String
    let read: Bool?
}

struct GroupMsgItem: Decodable, Identifiable {
    let id: Int64
    let groupId: Int64
    let from: String
    let text: String
    let kind: String
    let sentAt: String
}

struct ReactionCount: Decodable, Hashable {
    let emoji: String
    let count: Int
}

struct ChannelPostItem: Decodable, Identifiable {
    let id: Int64
    let channelId: Int64
    let author: String?
    let text: String
    let kind: String
    let sentAt: String
    let editedAt: String?
    let views: Int?
    let comments: Int?
    let reactions: [ReactionCount]?
    let myReaction: String?
    let mine: Bool?
}

struct GiftDef: Decodable, Identifiable, Hashable {
    let id: String
    let emoji: String
    let title: String
    let price: Int
    let rarity: String
    let colorFrom: String
    let colorTo: String
    let model: String
    let supply: Int
    let issued: Int
    let left: Int
}

struct BackdropDef: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let rarity: String
    let from: String
    let to: String
    let pattern: String
    let bonus: Double
}

struct SkinDef: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let rarity: String
    let from: String
    let to: String
    let pattern: String
    let bonus: Double
}

struct BackdropRarityDef: Decodable, Hashable {
    let name: String
    let from: String
    let to: String
    let bonus: Double
}

struct CoinsResponse: Decodable {
    let coins: Int
    let infinite: Bool
    let commission: Int
    let gifts: [GiftDef]
    let backdrops: [BackdropDef]
    let backdropRarity: [BackdropRarityDef]?
    let skins: [SkinDef]
}

struct GiftItemDto: Decodable, Identifiable, Hashable {
    let id: Int64
    let gift: String
    let emoji: String
    let title: String
    let price: Int
    let sellPrice: Int
    let num: Int
    let backdrop: String
    let backdropName: String
    let backdropRarity: String
    let backdropFrom: String
    let backdropTo: String
    let value: Int
    let model: String
    let rarity: String
    let colorFrom: String
    let colorTo: String
    let createdAt: String
    let from: String?
    let pinned: Bool?
    let skin: String
    let skinName: String
}

struct CollectionInfo: Decodable, Hashable {
    let count: Int
    let unique: Int
    let value: Int
    let byRarity: [String: Int]?
}

struct MineResponse: Decodable {
    let commission: Int
    let items: [GiftItemDto]
    let collection: CollectionInfo
}

struct SendGiftResponse: Decodable {
    let message: MsgItem
    let coins: Int
    let infinite: Bool?
    let item: GiftItemDto
    let itemId: Int64
    let cost: Int
}

struct RestyleResponse: Decodable {
    let item: GiftItemDto
    let coins: Int
    let cost: Int
    let value: Int?
    let message: MsgItem?
}

struct SellResponse: Decodable {
    let coins: Int
    let payout: Int?
    let value: Int?
}

struct BotCmd: Decodable, Hashable {
    let cmd: String?
    let desc: String?
}

struct BotFull: Decodable, Identifiable {
    let id: Int64
    let username: String
    let title: String
    let emoji: String?
    let description: String?
    let commands: [BotCmd]?
    let welcome: String?
    let prompt: String?
    let ai: Bool?
    let token: String?
    let createdAt: String?
}

struct BotPlan: Decodable {
    let title: String?
    let username: String?
    let emoji: String?
    let description: String?
    let commands: [BotCmd]?
    let welcome: String?
    let prompt: String?
}

// MARK: - UI-модели

enum ChatKind: Hashable {
    case dm(String)
    case group(Int64)
    case channel(Int64)
}

struct ChatTarget: Hashable {
    let kind: ChatKind
    let title: String
    let subtitle: String

    var key: String {
        switch kind {
        case .dm(let u): return "dm:" + u
        case .group(let id): return "g:" + String(id)
        case .channel(let id): return "c:" + String(id)
        }
    }
    var zoomID: String { "chat:" + key }
    var isChannel: Bool { if case .channel = kind { return true }; return false }
    var isGroup: Bool { if case .group = kind { return true }; return false }
    var dmUsername: String? { if case .dm(let u) = kind { return u }; return nil }
    var groupID: Int64? { if case .group(let id) = kind { return id }; return nil }
    var channelID: Int64? { if case .channel(let id) = kind { return id }; return nil }
}

struct ChatEntry: Identifiable, Hashable {
    let id: String
    let target: ChatTarget
    let title: String
    let preview: String
    let time: String
    let unread: Int
    let avatar: String?
    let isBot: Bool
    let online: Bool
    let muted: Bool
    let badge: String?
}

struct ChatMessage: Identifiable, Equatable {
    let id: Int64
    let from: String
    let text: String
    let kind: String
    let sentAt: String
    let mine: Bool
    var pending: Bool = false
    var read: Bool? = nil
}

enum Route: Hashable {
    case chat(ChatTarget, zoom: Bool)
    case gift(String)
}

/// Экраны, которые можно открыть из любого места (в т.ч. из настроек) поверх корня.
enum RootModal: Identifiable, Hashable {
    case contacts, newChat, createGroup, createChannel, ai, notifications, blocked, editProfile, stories, calls, channelSearch, botStudio

    var id: String {
        switch self {
        case .contacts: return "contacts"
        case .newChat: return "newChat"
        case .createGroup: return "createGroup"
        case .createChannel: return "createChannel"
        case .ai: return "ai"
        case .notifications: return "notifications"
        case .blocked: return "blocked"
        case .editProfile: return "editProfile"
        case .stories: return "stories"
        case .calls: return "calls"
        case .channelSearch: return "channelSearch"
        case .botStudio: return "botStudio"
        }
    }
}

struct BadgesResponse: Decodable {
    let developers: [String]
    let managers: [String]?
    let channels: [Int64]
    let owner: String?
}

struct InAppNotice: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let text: String
    let date: Date
    let target: ChatTarget?
}

struct PromoResponse: Decodable {
    let coins: Int
    let added: Int
}

struct UserProfile: Decodable {
    let username: String
    let online: Bool?
    let lastSeen: String?
    let avatar: String?
    let displayGifts: String?
    let displayGiftIds: String?
}

struct BotPublic: Decodable {
    let id: Int64
    let username: String
    let title: String
    let emoji: String?
    let description: String?
    let commands: [BotCmd]?
    let welcome: String?
    let isBot: Bool?
}

struct ChannelInfo: Decodable {
    let id: Int64
    let title: String
    let about: String?
    let username: String?
    let invite: String?
    let avatar: String?
    let comments: Bool?
    let signatures: Bool?
    let pinned: ChannelPostItem?
    let owner: String?
    let subscribers: Int?
    let role: String?
    let muted: Bool?
}

struct GroupMember: Decodable, Hashable {
    let username: String
    let avatar: String?
    let online: Bool?
}

struct GroupInfo: Decodable {
    let id: Int64
    let title: String
    let owner: String?
    let members: [GroupMember]?
}

// MARK: - Парсер подарков (11 частей 2.5, 9 частей 2.4, 3 части legacy)

struct ParsedGift: Equatable {
    var emoji: String = "🎁"
    var title: String = "Подарок"
    var price: Int = 0
    var giftId: String = ""
    var num: Int = 0
    var backdropId: String = "classic"
    var backdropName: String = "Классика"
    var model: String = ""
    var rarity: String = ""
    var skinId: String = "classic"
    var skinName: String = "Классика"
}

func parseGift(_ text: String) -> ParsedGift? {
    let p = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    guard p.count >= 3 else { return nil }
    var g = ParsedGift()
    g.emoji = p[0]
    g.title = p[1]
    g.price = Int(p[2]) ?? 0
    if p.count >= 9 {
        g.giftId = p[3]
        g.num = Int(p[4]) ?? 0
        g.backdropId = p[5]
        g.model = p[6]
        g.rarity = p[7]
        g.backdropName = p[8]
    } else {
        g.giftId = ""
        g.model = ""
    }
    if p.count >= 11 {
        g.skinId = p[9]
        g.skinName = p[10]
    }
    if g.model.isEmpty { g.model = g.giftId }
    return g
}

// MARK: - Превью для списка чатов

func previewText(kind: String, text: String) -> String {
    switch kind {
    case "gift":
        if let g = parseGift(text) { return "🎁 " + g.title }
        return "🎁 Подарок"
    case "photo": return "📷 Фото"
    case "video": return "🎬 Видео"
    case "voice": return "🎤 Голосовое сообщение"
    case "circle": return "⭕ Кружок"
    case "file": return "📎 Файл"
    case "sticker": return "Стикер"
    default: return text
    }
}
