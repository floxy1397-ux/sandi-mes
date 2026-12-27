import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

struct ChatScreenView: View {
    let target: ChatTarget
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var messages: [ChatMessage] = []
    @State private var text = ""
    @State private var loading = true
    @State private var error: String?
    @State private var atBottom = true
    @State private var activeSheet: ChatSheet?
    /// Новая идентичность листа при каждом открытии: SwiftUI не переиспользует состояние
    /// (иначе после отмены/сворачивания кружок мог навсегда застрять в «Готовим камеру…»,
    /// а голосовое — открыться в мёртвом состоянии 00:00).
    @State private var sheetToken = UUID()
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var videoItem: PhotosPickerItem?
    @State private var showVideoPicker = false
    @State private var showFileImporter = false
    @State private var mediaBusy = false
    @FocusState private var composerFocused: Bool

    private let bottomAnchor = "chat-bottom-anchor"

    private var isChannel: Bool { target.isChannel }
    private var myName: String { model.me?.username ?? "" }
    private var headerSubtitle: String {
        if !target.subtitle.isEmpty { return target.subtitle }
        return isChannel ? "канал" : "Sandi"
    }

    var body: some View {
        ZStack(alignment: .top) {
            ChatWallpaperView()
            content
            header
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isChannel {
                channelFooter
            } else {
                composer
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: target.key) {
            await initialLoad()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                if Task.isCancelled { break }
                // Если первый запрос не прошёл (таймаут/429 ngrok) — сами пробуем ещё раз, без «пустого» экрана.
                if messages.isEmpty && error != nil {
                    await initialLoad(silent: true)
                } else {
                    await poll()
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            Group {
            switch sheet {
            case .profile(let peer):
                PeerProfileView(target: peer).environmentObject(model)
            case .settings:
                SettingsView().environmentObject(model)
            case .contacts:
                ContactsView().environmentObject(model)
            case .ai:
                AIAssistantView().environmentObject(model)
            case .notifications:
                NotificationsView().environmentObject(model)
            case .editProfile:
                EditProfileView().environmentObject(model)
            case .attach:
                ChatAttachSheet(isBot: target.subtitle == "бот", isChannel: isChannel) { kind in
                    activeSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        switch kind {
                        case "photo": showPhotoPicker = true
                        case "video": showVideoPicker = true
                        case "file": showFileImporter = true
                        case "voice": sheetToken = UUID(); activeSheet = .voice
                        case "sticker": sheetToken = UUID(); activeSheet = .stickers
                        case "circle": sheetToken = UUID(); activeSheet = .circle
                        case "dictate": sheetToken = UUID(); activeSheet = .dictate
                        case "cmd": sheetToken = UUID(); activeSheet = .botCommands
                        default: break
                        }
                    }
                }
                .environmentObject(model)
            case .voice:
                VoiceRecorderSheet { url, secs in
                    activeSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { sendVoiceFile(url, secs) }
                }
            case .stickers:
                StickerPickerSheet { emoji in
                    activeSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { sendSticker(emoji) }
                }
            case .circle:
                CircleRecorderSheet { url, secs in
                    activeSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { sendCircleFile(url, secs) }
                }
            case .dictate:
                DictationSheet { dict in
                    let piece = dict.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !piece.isEmpty else { return }
                    if text.isEmpty { text = piece } else { text += (text.hasSuffix(" ") ? "" : " ") + piece }
                    composerFocused = true
                }
                .environmentObject(model)
            case .botCommands:
                BotCommandsSheet(username: target.dmUsername ?? "", title: target.title) { cmd in
                    sendCommand(cmd)
                }
                .environmentObject(model)
            case .channelCompose:
                if case .channel(let id) = target.kind {
                    ChannelPostComposer(channelId: id, channelTitle: target.title)
                        .environmentObject(model)
                }
            case .channelPost(let pid):
                if case .channel(let id) = target.kind {
                    ChannelPostDetailView(channelId: id, postId: pid, channelTitle: target.title)
                        .environmentObject(model)
                }
            case .stories:
                StoriesView().environmentObject(model)
            case .calls:
                CallsHistoryView().environmentObject(model)
            case .channelSearch:
                ChannelSearchView().environmentObject(model)
            case .botStudio:
                BotStudioView().environmentObject(model)
            }
            }
            .id(sheetToken)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            handlePhotoItem(item)
        }
        .photosPicker(isPresented: $showVideoPicker, selection: $videoItem, matching: .videos)
        .onChange(of: videoItem) { _, item in
            guard let item else { return }
            handleVideoItem(item)
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { handleFileURL(url) }
            case .failure:
                model.showToast("Не удалось выбрать файл", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
            }
        }
    }

    // MARK: - Контент

    @ViewBuilder
    private var content: some View {
        if loading && messages.isEmpty {
            VStack(spacing: 12) {
                ProgressView().tint(Sandi.accent)
                Text("Загружаем сообщения…").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error, messages.isEmpty {
            VStack(spacing: 14) {
                ErrorBanner(text: error)
                PrimaryButton(title: "Повторить", systemImage: "arrow.clockwise") {
                    Task { await initialLoad() }
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if messages.isEmpty {
            EmptyStateView(
                icon: isChannel ? "megaphone" : "bubble.left.and.text.bubble.right",
                title: isChannel ? "Пока нет постов" : "Начните переписку",
                subtitle: isChannel ? "Посты канала появятся здесь. Публикация, реакции и комментарии — прямо в приложении." : "Напишите первое сообщение — оно появится здесь."
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            messageList
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(Array(messages.enumerated()), id: \.element.id) { idx, m in
                        let prev = idx > 0 ? messages[idx - 1] : nil
                        let newDay = prev == nil || !sameDay(prev!.sentAt, m.sentAt)
                        if newDay {
                            Text(Fmt.dayHeader(m.sentAt))
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Sandi.muted)
                                .padding(.horizontal, 11).padding(.vertical, 5)
                                .sandiGlassCapsule()
                                .padding(.top, 10).padding(.bottom, 2)
                        }
                        MessageRow(
                            message: m,
                            target: target,
                            isChannel: isChannel,
                            myName: myName,
                            token: model.token,
                            reduceMotion: reduceMotion,
                            onOpenGift: { giftId in
                                if !giftId.isEmpty { model.push(.gift(giftId)) }
                            },
                            onOpenPost: { pid in activeSheet = .channelPost(pid) },
                            onTapAuthor: { name in
                                activeSheet = .profile(.user(username: name, title: name))
                            }
                        )
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.86, anchor: m.mine ? .bottomTrailing : .bottomLeading)
                                .combined(with: .opacity)
                                .combined(with: .offset(y: m.mine ? 26 : 22)),
                            removal: .opacity
                        ))
                    }
                    Color.clear.frame(height: 1).id(bottomAnchor)
                }
                .padding(.horizontal, 10)
                .padding(.top, 66)
                .padding(.bottom, 8)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: Bool.self) { geo in
                let visible = geo.contentOffset.y + geo.containerSize.height
                return visible >= geo.contentSize.height - 140
            } action: { _, newValue in
                atBottom = newValue
            }
            .onChange(of: messages.count) { oldValue, newValue in
                guard newValue > oldValue, atBottom else { return }
                withAnimation(Motion.appear) {
                    proxy.scrollTo(bottomAnchor, anchor: .bottom)
                }
            }
            .onChange(of: text.isEmpty) { _, _ in
                if atBottom {
                    withAnimation(Motion.appear) { proxy.scrollTo(bottomAnchor, anchor: .bottom) }
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    proxy.scrollTo(bottomAnchor, anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            GlassIconButton(systemName: "chevron.left", size: 42) {
                Haptics.light()
                model.pop()
            }
            HStack(spacing: 9) {
                headerAvatar
                VStack(alignment: .leading, spacing: 0) {
                    Text(target.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    Text(headerSubtitle)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Sandi.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .frame(height: 44)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .sandiGlassCapsule()
            .onTapGesture { openProfileSheet() }

            if let dm = target.dmUsername, target.subtitle != "бот" {
                GlassIconButton(systemName: "phone.fill", size: 42) {
                    callNative(dm, video: false)
                }
                .accessibilityLabel("Позвонить")
            }

            Menu {
                Button { openProfileSheet() } label: { Label("Профиль", systemImage: "person.crop.circle") }
                if let dm = target.dmUsername, target.subtitle != "бот" {
                    Button { callNative(dm, video: false) } label: { Label("Аудиозвонок", systemImage: "phone.fill") }
                    Button { callNative(dm, video: true) } label: { Label("Видеозвонок", systemImage: "video.fill") }
                }
                Divider()
                Button { Task { await poll() } } label: { Label("Обновить", systemImage: "arrow.clockwise") }
                Button { activeSheet = .settings } label: { Label("Настройки", systemImage: "gearshape.fill") }
                Button { activeSheet = .contacts } label: { Label("Контакты (кто онлайн)", systemImage: "circle.dashed") }
                Button { activeSheet = .stories } label: { Label("Истории", systemImage: "play.circle.fill") }
                Button { activeSheet = .ai } label: { Label("ИИ-помощник", systemImage: "sparkles") }
                Button { activeSheet = .notifications } label: { Label("Уведомления", systemImage: "bell.fill") }
                Button { activeSheet = .calls } label: { Label("Звонки", systemImage: "phone.fill") }
                Button { activeSheet = .editProfile } label: { Label("Редактировать профиль", systemImage: "person.crop.circle") }
                if isChannel {
                    Button { activeSheet = .channelCompose } label: { Label("Написать пост", systemImage: "square.and.pencil") }
                    Button { activeSheet = .channelSearch } label: { Label("Найти канал", systemImage: "magnifyingglass") }
                }
                if target.subtitle == "бот" {
                    Button { activeSheet = .botCommands } label: { Label("Команды бота", systemImage: "terminal.fill") }
                    Button { activeSheet = .botStudio } label: { Label("Редактор ботов", systemImage: "slider.horizontal.3") }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Sandi.text)
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
                    .sandiGlass(Circle(), interactive: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(
            LinearGradient(colors: [Sandi.bg.opacity(0.86), Sandi.bg.opacity(0.55), Sandi.bg.opacity(0)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private var headerAvatar: some View {
        if isChannel {
            if let av = channelAvatar {
                AvatarView(title: target.title, imageId: AppModel.avatarImageId(av), token: model.token, size: 30, emoji: "📢")
            } else {
                AvatarView(title: target.title, imageId: nil, token: model.token, size: 30, emoji: "📢")
            }
        } else {
            AvatarView(
                title: target.title,
                imageId: nil,
                token: model.token,
                size: 30,
                emoji: target.subtitle == "бот" ? "🤖" : (target.title == "Избранное" ? "🔖" : nil)
            )
        }
    }

    private var channelAvatar: String? {
        if let id = target.channelID {
            return model.chats.first(where: { $0.target.channelID == id })?.avatar
        }
        return nil
    }

    // MARK: - Composer

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if mediaBusy {
                ProgressView()
                    .tint(Sandi.text)
                    .scaleEffect(0.85)
                    .frame(width: 40, height: 40)
                    .sandiGlass(Circle())
            } else {
                GlassIconButton(systemName: "plus", size: 40) {
                    sheetToken = UUID(); activeSheet = .attach
                }
            }
            HStack(alignment: .bottom, spacing: 6) {
                TextField("Сообщение", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.system(size: 16, weight: .regular, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .tint(Sandi.accent3)
                    .focused($composerFocused)
                    .padding(.leading, 14)
                    .padding(.vertical, 10)
                    .padding(.trailing, 2)
                Button {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        // Микрофон: голосовые, кружки, набор голосом и стикеры — в листе вложений.
                        sheetToken = UUID(); activeSheet = .attach
                    } else {
                        sendText()
                    }
                } label: {
                    Image(systemName: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "mic.fill" : "arrow.up")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background {
                            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Circle().fill(Color.white.opacity(0.14))
                            } else {
                                Circle().fill(Sandi.accentGradient)
                            }
                        }
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                        .contentShape(Circle())
                }
                .buttonStyle(PressScaleStyle(scale: 0.9))
                .padding(5)
            }
            .sandiGlassCapsule(interactive: false)
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(
            LinearGradient(colors: [Sandi.bg.opacity(0), Sandi.bg.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        )
    }

    private var channelFooter: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.light()
                activeSheet = .channelCompose
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "square.and.pencil").font(.system(size: 13, weight: .bold))
                    Text("Написать пост").font(.system(size: 14, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(Sandi.accentGradient))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle(scale: 0.97))

            Button {
                Haptics.light()
                activeSheet = .channelSearch
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Sandi.text)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                    .sandiGlass(Circle(), interactive: true)
            }
            .buttonStyle(PressScaleStyle(scale: 0.94))
            .accessibilityLabel("Найти канал")
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(
            LinearGradient(colors: [Sandi.bg.opacity(0), Sandi.bg.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        )
    }

    // MARK: - Загрузка/отправка

    private func sameDay(_ a: String, _ b: String) -> Bool {
        guard let da = Fmt.date(a), let db = Fmt.date(b) else { return true }
        return Calendar.current.isDate(da, inSameDayAs: db)
    }

    private func nowISO() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }

    private func initialLoad(silent: Bool = false) async {
        if !silent { loading = messages.isEmpty }
        var lastError: String?
        for attempt in 0..<3 {
            do {
                let rows = try await model.loadMessages(target)
                messages = rows
                error = nil
                loading = false
                await model.markRead(target)
                return
            } catch let e as APIError {
                lastError = e.message
                if e.status == 401 { break }
            } catch {
                lastError = "Не удалось загрузить сообщения"
            }
            if attempt < 2 {
                try? await Task.sleep(nanoseconds: UInt64(700_000_000 + attempt * 800_000_000))
            }
        }
        loading = false
        if messages.isEmpty {
            error = lastError ?? "Не удалось загрузить сообщения"
        }
    }

    private func poll() async {
        do {
            let rows = try await model.loadMessages(target)
            if error != nil { error = nil }
            let oldIds = Set(messages.filter { !$0.pending }.map { $0.id })
            let pending = messages.filter { $0.pending }
            let incoming = rows.filter { !oldIds.contains($0.id) && !$0.mine }
            let changed = rows.count != messages.filter({ !$0.pending }).count
                || rows.last?.id != messages.filter({ !$0.pending }).last?.id
                || rows.last?.text != messages.filter({ !$0.pending }).last?.text
            guard changed || !incoming.isEmpty else { return }
            let merged = rows + pending
            if reduceMotion {
                messages = merged
            } else {
                withAnimation(Motion.appear) { messages = merged }
            }
            if let last = incoming.last {
                model.noteIncoming(target, text: last.text, kind: last.kind, time: last.sentAt)
                Haptics.light()
            }
            if !incoming.isEmpty { await model.markRead(target) }
        } catch {
            // тихо: следующая попытка через 1.8 с; если сообщений нет — их догрузит цикл initialLoad(silent:)
        }
    }

    // MARK: - Профиль и звонки

    private func openProfileSheet() {
        switch target.kind {
        case .dm(let u):
            activeSheet = .profile(.user(username: u, title: target.title))
        case .channel(let id):
            activeSheet = .profile(.channel(id: id, title: target.title))
        case .group(let id):
            activeSheet = .profile(.group(id: id, title: target.title))
        }
    }

    private func callNative(_ username: String, video: Bool) {
        Haptics.medium()
        CallCenter.shared.startCall(to: username, video: video)
    }

    // MARK: - Нативные вложения (фото, файл, голосовое, стикер)

    private func handlePhotoItem(_ item: PhotosPickerItem) {
        Task { @MainActor in
            photoItem = nil
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let img = UIImage(data: data),
                  let jpg = img.jpegData(compressionQuality: 0.86) else {
                model.showToast("Не удалось прочитать фото", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                return
            }
            sendPhoto(jpg, name: "photo.jpg", mime: "image/jpeg")
        }
    }

    private func handleFileURL(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let name = url.lastPathComponent.isEmpty ? "file" : url.lastPathComponent
        do {
            let data = try Data(contentsOf: url)
            if data.count > 100 * 1024 * 1024 {
                model.showToast("Файл больше 100 МБ", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                return
            }
            let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            sendFile(data, name: name, mime: mime)
        } catch {
            model.showToast("Не удалось прочитать файл", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
        }
    }

    private func sendPhoto(_ data: Data, name: String, mime: String) {
        guard !mediaBusy else { return }
        mediaBusy = true
        Haptics.medium()
        Task { @MainActor in
            do {
                let m = try await model.sendNativePhoto(data: data, filename: name, mime: mime, to: target)
                mediaBusy = false
                appendSent(m)
            } catch {
                mediaBusy = false
                model.showToast((error as? APIError)?.message ?? "Не удалось отправить фото", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                Haptics.error()
            }
        }
    }

    private func sendFile(_ data: Data, name: String, mime: String) {
        guard !mediaBusy else { return }
        mediaBusy = true
        Haptics.medium()
        Task { @MainActor in
            do {
                let m = try await model.sendNativeFile(data: data, filename: name, mime: mime, to: target)
                mediaBusy = false
                appendSent(m)
            } catch {
                mediaBusy = false
                model.showToast((error as? APIError)?.message ?? "Не удалось отправить файл", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                Haptics.error()
            }
        }
    }

    private func sendVoiceFile(_ url: URL, _ seconds: Int) {
        guard !mediaBusy else { return }
        mediaBusy = true
        Haptics.medium()
        Task { @MainActor in
            do {
                let m = try await model.sendNativeVoice(fileURL: url, seconds: max(1, seconds), to: target)
                mediaBusy = false
                appendSent(m)
            } catch {
                mediaBusy = false
                model.showToast((error as? APIError)?.message ?? "Не удалось отправить голосовое", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                Haptics.error()
            }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func sendSticker(_ emoji: String) {
        Haptics.light()
        Task { @MainActor in
            do {
                let m = try await model.sendNativeSticker(emoji, to: target)
                appendSent(m)
            } catch {
                model.showToast((error as? APIError)?.message ?? "Не удалось отправить стикер", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                Haptics.error()
            }
        }
    }

    private func handleVideoItem(_ item: PhotosPickerItem) {
        Task { @MainActor in
            videoItem = nil
            guard let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty else {
                model.showToast("Не удалось прочитать видео", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                return
            }
            if data.count > 60 * 1024 * 1024 {
                model.showToast("Видео больше 60 МБ", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                return
            }
            let type = item.supportedContentTypes.first
            let ext = type?.preferredFilenameExtension ?? "mov"
            let mime = type?.preferredMIMEType ?? "video/quicktime"
            sendVideo(data, name: "video.\(ext)", mime: mime)
        }
    }

    private func sendVideo(_ data: Data, name: String, mime: String) {
        guard !mediaBusy else { return }
        mediaBusy = true
        Haptics.medium()
        Task { @MainActor in
            do {
                let m = try await model.sendNativeVideo(data: data, filename: name, mime: mime, to: target)
                mediaBusy = false
                appendSent(m)
            } catch {
                mediaBusy = false
                model.showToast((error as? APIError)?.message ?? "Не удалось отправить видео", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                Haptics.error()
            }
        }
    }

    private func sendCircleFile(_ url: URL, _ seconds: Int) {
        guard !mediaBusy else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        mediaBusy = true
        Haptics.medium()
        Task { @MainActor in
            do {
                let m = try await model.sendNativeCircle(fileURL: url, seconds: max(1, seconds), to: target)
                mediaBusy = false
                appendSent(m)
            } catch {
                mediaBusy = false
                model.showToast((error as? APIError)?.message ?? "Не удалось отправить кружок", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                Haptics.error()
            }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func sendCommand(_ cmd: String) {
        let raw = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        Haptics.medium()
        Task { @MainActor in
            do {
                let m = try await model.sendText(raw, to: target)
                appendSent(m)
            } catch {
                model.showToast((error as? APIError)?.message ?? "Не удалось отправить команду", icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                Haptics.error()
            }
        }
    }

    private func appendSent(_ m: ChatMessage) {
        if reduceMotion {
            messages.append(m)
        } else {
            withAnimation(Motion.send) { messages.append(m) }
        }
        atBottom = true
    }

    private func sendText() {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        text = ""
        Haptics.medium()
        let tempId: Int64 = -Int64(Date().timeIntervalSince1970 * 1000) - Int64.random(in: 0...999)
        let pending = ChatMessage(id: tempId, from: myName, text: raw, kind: "text", sentAt: nowISO(), mine: true, pending: true, read: false)
        if reduceMotion {
            messages.append(pending)
        } else {
            withAnimation(Motion.send) { messages.append(pending) }
        }
        atBottom = true
        Task {
            do {
                let real = try await model.sendText(raw, to: target)
                await MainActor.run {
                    if reduceMotion {
                        messages.removeAll { $0.id == tempId }
                        if !messages.contains(where: { $0.id == real.id }) { messages.append(real) }
                    } else {
                        withAnimation(Motion.send) {
                            messages.removeAll { $0.id == tempId }
                            if !messages.contains(where: { $0.id == real.id }) { messages.append(real) }
                        }
                    }
                }
            } catch let err {
                let message = (err as? APIError)?.message ?? "Не удалось отправить сообщение"
                await MainActor.run {
                    messages.removeAll { $0.id == tempId }
                    text = raw
                    model.showToast(message, icon: "exclamationmark.triangle.fill", color: Sandi.danger)
                    Haptics.error()
                }
            }
        }
    }
}

// MARK: - Строка сообщения

struct MessageRow: View {
    let message: ChatMessage
    let target: ChatTarget
    let isChannel: Bool
    let myName: String
    let token: String?
    let reduceMotion: Bool
    let onOpenGift: (String) -> Void
    let onOpenPost: (Int64) -> Void
    let onTapAuthor: (String) -> Void

    private var mine: Bool { message.mine }
    private var isGift: Bool { message.kind == "gift" }
    private var isText: Bool { message.kind == "text" }
    private var parsedGift: ParsedGift? { isGift ? parseGift(message.text) : nil }

    var body: some View {
        if isChannel {
            channelPost
        } else {
            bubbleRow
        }
    }

    private var bubbleRow: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if mine { Spacer(minLength: 46) }
            VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
                if !mine && target.isGroup && !message.from.isEmpty && message.from != target.title {
                    Text(message.from)
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(authorColor(message.from))
                        .padding(.leading, 6)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Haptics.light()
                            onTapAuthor(message.from)
                        }
                }
                bubbleContent
                    .contextMenu {
                        if isText {
                            Button {
                                UIPasteboard.general.string = message.text
                                Haptics.light()
                            } label: { Label("Копировать текст", systemImage: "doc.on.doc") }
                        }
                    }
                HStack(spacing: 4) {
                    Text(Fmt.messageTime(message.sentAt))
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(mine ? Color.white.opacity(0.72) : Sandi.faint)
                    if message.pending {
                        ProgressView().scaleEffect(0.45).tint(mine ? .white : Sandi.accent)
                    } else if mine {
                        Image(systemName: (message.read ?? false) ? "checkmark" : "checkmark")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(Color.white.opacity(0.75))
                    }
                }
                .padding(.horizontal, 6)
            }
            if !mine { Spacer(minLength: 46) }
        }
    }

    @ViewBuilder
    private var bubbleContent: some View {
        if let g = parsedGift {
            GiftBubble(gift: g, mine: mine, onOpen: { onOpenGift(g.giftId) })
        } else if message.kind == "circle" || message.kind == "video" {
            NativePlayableVideo(kind: message.kind, text: message.text, mine: mine, token: token)
        } else if ["photo", "file", "voice", "sticker"].contains(message.kind) {
            NativeMediaContent(kind: message.kind, text: message.text, mine: mine, token: token, onOpenWeb: {})
        } else if isText {
            Text(message.text)
                .font(.system(size: 16, weight: .regular, design: .rounded))
                .foregroundStyle(mine ? Color.white : Sandi.text)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background {
                    if mine {
                        RoundedRectangle(cornerRadius: 19, style: .continuous).fill(Sandi.bubbleOut)
                    } else {
                        RoundedRectangle(cornerRadius: 19, style: .continuous).fill(Color.white.opacity(0.082))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .strokeBorder(mine ? Color.white.opacity(0.18) : Color.white.opacity(0.09), lineWidth: 0.7)
                )
                .sandiShadow(0.35)
        } else {
            HStack(spacing: 9) {
                Image(systemName: mediaIcon(message.kind))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Sandi.accent3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(previewText(kind: message.kind, text: message.text))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(mine ? Color.white : Sandi.text)
                        .lineLimit(2)
                    Text("Вложение").font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(mine ? Color.white.opacity(0.75) : Sandi.muted)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(mine ? AnyShapeStyle(Sandi.bubbleOut) : AnyShapeStyle(Color.white.opacity(0.082))))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
        }
    }

    private var channelPost: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !message.from.isEmpty && message.from != target.title {
                Text(message.from)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Sandi.accent3)
            }
            if let g = parsedGift {
                GiftBubble(gift: g, mine: false, onOpen: { onOpenGift(g.giftId) })
            } else if message.kind == "circle" || message.kind == "video" {
                NativePlayableVideo(kind: message.kind, text: message.text, mine: false, token: token)
            } else if ["photo", "file", "voice", "sticker"].contains(message.kind) {
                NativeMediaContent(kind: message.kind, text: message.text, mine: false, token: token, onOpenWeb: {})
            } else if isText {
                Text(message.text)
                    .font(.system(size: 16, weight: .regular, design: .rounded))
                    .foregroundStyle(Sandi.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 9) {
                    Image(systemName: mediaIcon(message.kind)).foregroundStyle(Sandi.accent3)
                    Text(previewText(kind: message.kind, text: message.text)).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.text)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
            }
            HStack(spacing: 6) {
                Text(Fmt.messageTime(message.sentAt))
                if message.mine {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 10, weight: .bold))
                    Text("Реакции и комментарии").font(.system(size: 10.5, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Sandi.accent3)
            }
            .font(.system(size: 10.5, weight: .medium, design: .rounded))
            .foregroundStyle(Sandi.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7))
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            Haptics.light()
            onOpenPost(message.id)
        }
        .contextMenu {
            Button {
                Haptics.light()
                onOpenPost(message.id)
            } label: { Label("Реакции и комментарии", systemImage: "bubble.left.and.bubble.right.fill") }
            if isText {
                Button {
                    UIPasteboard.general.string = message.text
                    Haptics.light()
                } label: { Label("Копировать текст", systemImage: "doc.on.doc") }
            }
        }
    }

    private func mediaIcon(_ kind: String) -> String {
        switch kind {
        case "photo": return "photo.fill"
        case "video": return "video.fill"
        case "voice": return "waveform"
        case "circle": return "video.circle.fill"
        case "file": return "paperclip"
        default: return "square.dashed"
        }
    }

    private func authorColor(_ name: String) -> Color {
        let palette: [Color] = [Color(hex: "5CC8FF"), Color(hex: "FFD166"), Color(hex: "FF8FA3"), Color(hex: "A78BFA"), Color(hex: "6EE7B7"), Color(hex: "FDBA74")]
        var h: UInt64 = 5381
        for b in name.utf8 { h = (h &* 33) &+ UInt64(b) }
        return palette[Int(h % UInt64(palette.count))]
    }
}

// MARK: - Пузырь подарка

struct GiftBubble: View {
    let gift: ParsedGift
    let mine: Bool
    let onOpen: () -> Void
    @EnvironmentObject var model: AppModel

    private var rarityColor: Color {
        if !gift.rarity.isEmpty { return Sandi.rarityColor(gift.rarity) }
        if let d = model.giftDef(gift.giftId) { return Sandi.rarityColor(d.rarity) }
        return Sandi.gold
    }

    private var value: Int {
        if gift.price > 0 { return model.giftValue(price: gift.price, backdropId: gift.backdropId, skinId: gift.skinId) }
        return 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                GiftImage(id: gift.model.isEmpty ? gift.giftId : gift.model, size: 78)
                    .shadow(color: rarityColor.opacity(0.5), radius: 14, x: 0, y: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(gift.title)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Sandi.text)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        if !gift.rarity.isEmpty {
                            Text(gift.rarity)
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(rarityColor)
                                .padding(.horizontal, 6).padding(.vertical, 2.5)
                                .background(Capsule().fill(rarityColor.opacity(0.16)))
                        }
                        if gift.num > 0 {
                            Text("#\(gift.num)")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Sandi.muted)
                        }
                    }
                    HStack(spacing: 4) {
                        if gift.backdropName != "Классика" && !gift.backdropName.isEmpty {
                            Text(gift.backdropName).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.muted)
                                .padding(.horizontal, 5).padding(.vertical, 2).background(Capsule().fill(Color.white.opacity(0.07)))
                        }
                        if gift.skinName != "Классика" && !gift.skinName.isEmpty {
                            Text("✦ " + gift.skinName).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.gold)
                                .padding(.horizontal, 5).padding(.vertical, 2).background(Capsule().fill(Sandi.gold.opacity(0.12)))
                        }
                    }
                    if value > 0 {
                        Text("Ценность \(Fmt.num(value)) scoins")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(rarityColor)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .frame(maxWidth: 290, alignment: .leading)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 21, style: .continuous).fill(Color(hex: "11162E"))
                RoundedRectangle(cornerRadius: 21, style: .continuous)
                    .fill(LinearGradient(colors: [rarityColor.opacity(0.30), rarityColor.opacity(0.06), Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 21, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.16), Color.clear], startPoint: .top, endPoint: .center))
                    .padding(1)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(rarityColor.opacity(0.45), lineWidth: 1))
        .shadow(color: rarityColor.opacity(0.28), radius: 16, x: 0, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
        .onTapGesture {
            Haptics.light()
            onOpen()
        }
    }
}


// MARK: - Листы переписки

private enum ChatSheet: Identifiable {
    case profile(PeerTarget)
    case settings
    case attach
    case voice
    case stickers
    case contacts
    case ai
    case notifications
    case editProfile
    case circle
    case dictate
    case botCommands
    case channelCompose
    case channelPost(Int64)
    case stories
    case calls
    case channelSearch
    case botStudio

    var id: String {
        switch self {
        case .profile(let p): return "p:" + p.id
        case .settings: return "settings"
        case .attach: return "attach"
        case .voice: return "voice"
        case .stickers: return "stickers"
        case .contacts: return "contacts"
        case .ai: return "ai"
        case .notifications: return "notifications"
        case .editProfile: return "editProfile"
        case .circle: return "circle"
        case .dictate: return "dictate"
        case .botCommands: return "botCommands"
        case .channelCompose: return "channelCompose"
        case .channelPost(let pid): return "channelPost:" + String(pid)
        case .stories: return "stories"
        case .calls: return "calls"
        case .channelSearch: return "channelSearch"
        case .botStudio: return "botStudio"
        }
    }
}

/// Лист вложений: все кнопки старого композера (фото/файл, голосовое, кружок, набор голосом, стикеры, команды бота).
/// Сами медиа-функции открываются в веб-режиме прямо в этом чате — там же, где они работали в старой версии.
private struct ChatAttachSheet: View {
    let isBot: Bool
    let isChannel: Bool
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Вложения").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Sandi.text)
                    Text("Фото, видео, голосовые, кружки и стикеры").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Sandi.muted)
                }
                Spacer()
            }
            .padding(.top, 8)

            VStack(spacing: 8) {
                row("photo.on.rectangle.angled", "Фото", "Выбрать из галереи", Sandi.accent3, "photo")
                row("video.fill", "Видео", "Ролик из галереи до 60 МБ", Sandi.accent, "video")
                row("doc.fill", "Файл", "Документ до 100 МБ", Sandi.accent, "file")
                row("waveform", "Голосовое сообщение", "Записать и отправить", Sandi.accent2, "voice")
                if !isBot {
                    row("video.circle.fill", "Кружок", "Короткое видео с камеры", Sandi.accent2, "circle")
                }
                row("mic.badge.plus", "Набор голосом", "Сказать — Sandi напишет", Sandi.success, "dictate")
                row("face.smiling.fill", "Стикеры", "Отправить эмодзи", Sandi.gold, "sticker")
                if isBot {
                    row("terminal.fill", "Команды бота", "Список команд этого бота", Sandi.accent3, "cmd")
                }
            }

            Text("Всё отправляется нативно, без веб-режима: фото, видео, файлы, голосовые, кружки, стикеры и набор голосом.")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Sandi.faint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Sandi.bg)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ icon: String, _ title: String, _ subtitle: String, _ tint: Color, _ kind: String) -> some View {
        Button {
            Haptics.light()
            onPick(kind)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(tint.opacity(0.16)).frame(width: 38, height: 38)
                    Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Sandi.text)
                    Text(subtitle).font(.system(size: 11.5, weight: .medium, design: .rounded)).foregroundStyle(Sandi.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Sandi.faint)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.055)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressScaleStyle(scale: 0.97))
    }
}
