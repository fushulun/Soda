//
//  MusicFreeScreen.swift
//  MusicFree 插件：导入 .js → 搜索 → 直接播
//

import SwiftUI
import UniformTypeIdentifiers

struct MusicFreeScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var engine = MusicFreeEngine.shared
    @ObservedObject private var accounts = MFAccountStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPluginID: String?
    @State private var keyword = ""
    @State private var results: [MusicFreeEngine.MFSearchHit] = []
    /// 空 = 全部启用插件；非空 = 只在选中的插件里搜
    @State private var filterPlugins: Set<String> = []
    @State private var isSearching = false
    @State private var playingID: String?
    @State private var showImporter = false
    @State private var showImportOptions = false
    @State private var showURLInput = false
    @State private var urlText = ""
    @State private var errorText: String?
    @State private var lastQuery = ""
    @State private var isImporting = false
    @State private var showAccount = false
    @State private var showPlaylists = false

    private var currentPlugin: MFPlugin? {
        engine.plugins.first { $0.id == selectedPluginID } ?? engine.plugins.first
    }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    if let plugin = currentPlugin, accounts.isExpired(plugin.id) {
                        expiredBanner(plugin)
                    }
                    pluginRow
                    searchBar
                    content
                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)
            .scrollDismissesKeyboard(.interactively)

            topBar

            if isImporting {
                VStack(spacing: 10) {
                    ProgressView().tint(Soda.accent)
                    Text("正在加载插件…")
                        .font(.soda(12, .medium))
                        .foregroundStyle(Soda.textSecond)
                    Text("混淆脚本首次执行要 1 秒左右")
                        .font(.soda(10))
                        .foregroundStyle(Soda.textTertiary)
                }
                .padding(22)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Soda.ink(0.08), lineWidth: 0.7)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.22).ignoresSafeArea())
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.item],
                      allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .confirmationDialog("导入插件", isPresented: $showImportOptions, titleVisibility: .visible) {
            Button("从文件导入 .js") { showImporter = true }
            Button("从链接导入") {
                urlText = ""
                showURLInput = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("链接形如 https://raw.githubusercontent.com/.../plugins/qq-source.plugin.js")
        }
        .alert("从链接导入", isPresented: $showURLInput) {
            TextField("https://.../plugin.js", text: $urlText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("取消", role: .cancel) { urlText = "" }
            Button("导入") { importFromURL() }
        }
        .sheet(isPresented: $showPlaylists) {
            if let plugin = currentPlugin {
                MFPlaylistsSheet(plugin: plugin)
                    .presentationDetents([.large])
                    .presentationCornerRadius(Soda.Radius.sheet)
                    .presentationBackground(Soda.bgElevated)
            }
        }
        .sheet(isPresented: $showAccount) {
            if let plugin = currentPlugin {
                MFAccountSheet(plugin: plugin)
                    .presentationDetents([.fraction(0.72), .large])
                    .presentationDragIndicator(.hidden)
                    .presentationCornerRadius(Soda.Radius.sheet)
                    .presentationBackground(Soda.bgElevated)
            }
        }
        .task { await verifyAccounts() }
        .onChange(of: player.isPlayerPresented) { _, presented in
            if presented { dismiss() }
        }
        .alert("提示", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
    }

    // MARK: 顶栏 / 头部

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
            if isImporting {
                ProgressView().tint(Soda.accent).frame(width: 36, height: 36)
            } else {
                if let plugin = currentPlugin, accounts.isLoggedIn(plugin.id) {
                    Button { showPlaylists = true } label: {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Soda.textSecond)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Soda.ink(0.06)))
                    }
                    .buttonStyle(BounceButtonStyle())
                }
                if currentPlugin != nil {
                    Button { showAccount = true } label: {
                        Image(systemName: accounts.isLoggedIn(currentPlugin?.id ?? "") ? "person.crop.circle.fill" : "person.crop.circle")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(accounts.isLoggedIn(currentPlugin?.id ?? "") ? Soda.accent : Soda.textSecond)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Soda.ink(0.06)))
                    }
                    .buttonStyle(BounceButtonStyle())
                }
                GlassCircleButton(icon: "plus", size: 36) { showImportOptions = true }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("MusicFree 插件")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text("导入 .js 插件后可以直接搜索并播放，插件自带 search / getMediaSource。")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 14)
    }

    // MARK: 登录过期提示

    private func expiredBanner(_ plugin: MFPlugin) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Soda.star)

            VStack(alignment: .leading, spacing: 1) {
                Text("\(plugin.name) 登录已过期")
                    .font(.soda(12, .semibold))
                    .foregroundStyle(Soda.textPrimary)
                Text("重新扫码或换 Cookie 才能拿到高码率和私人歌单")
                    .font(.soda(10))
                    .foregroundStyle(Soda.textTertiary)
            }

            Spacer(minLength: 4)

            Button {
                showAccount = true
            } label: {
                Text("重新登录")
                    .font(.soda(11.5, .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Soda.star.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Soda.star.opacity(0.28), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    // MARK: 插件选择

    @ViewBuilder
    private var pluginRow: some View {
        if engine.plugins.isEmpty {
            Button {
                showImporter = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.down").font(.system(size: 12, weight: .bold))
                    Text("导入插件 .js").font(.soda(13.5, .bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        filterPlugins = []
                        results = []
                    } label: {
                        Text("全部")
                            .font(.soda(12.5, .bold))
                            .foregroundStyle(filterPlugins.isEmpty ? .black : Soda.textSecond)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(filterPlugins.isEmpty ? Soda.accent : Soda.ink(0.06)))
                    }
                    .buttonStyle(.plain)

                    ForEach(engine.plugins) { plugin in
                        Button {
                            if filterPlugins.contains(plugin.id) {
                                filterPlugins.remove(plugin.id)
                            } else {
                                filterPlugins.insert(plugin.id)
                            }
                            results = []
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 3) {
                                    Text(plugin.name)
                                        .font(.soda(12.5, .bold))
                                        .foregroundStyle(isPicked(plugin) ? .black : Soda.textSecond)
                                    if accounts.isLoggedIn(plugin.id) {
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 7, weight: .bold))
                                            .foregroundStyle(isPicked(plugin) ? .black.opacity(0.6) : Soda.accent)
                                    }
                                }
                                Text(plugin.platform)
                                    .font(.soda(9.5))
                                    .foregroundStyle(isPicked(plugin) ? .black.opacity(0.55) : Soda.textTertiary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(isPicked(plugin) ? Soda.accent : Soda.ink(0.06)))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                engine.remove(plugin.id)
                                if currentPlugin?.id == plugin.id { results = [] }
                            } label: {
                                Label("删除插件", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
            .padding(.bottom, 8)
        }
    }

    // MARK: 搜索框

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Soda.textTertiary)
                TextField("搜索歌曲、歌手", text: $keyword)
                    .font(.soda(14))
                    .foregroundStyle(Soda.textPrimary)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { search() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Capsule().fill(Soda.ink(0.06)))
            .overlay(Capsule().strokeBorder(Soda.ink(0.06), lineWidth: 0.6))

            Button {
                search()
            } label: {
                Text(isSearching ? "…" : "搜索")
                    .font(.soda(13, .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(isSearching || currentPlugin == nil)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    // MARK: 结果

    @ViewBuilder
    private var content: some View {
        if engine.plugins.isEmpty {
            emptyState
        } else if isSearching {
            searchingState
        } else if results.isEmpty {
            hintState
        } else {
            LazyVStack(spacing: 0) {
                ForEach(results) { hit in
                    row(hit)
                    Divider().overlay(Soda.divider).padding(.leading, 74)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "puzzlepiece.extension")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("还没有导入 MusicFree 插件")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("插件是一份 .js（module.exports 里带 search / getMediaSource）\n右下角 + 导入，然后在上面搜索")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var searchingState: some View {
        VStack(spacing: 10) {
            ProgressView().tint(Soda.accent)
            Text("正在搜「\(lastQuery)」…")
                .font(.soda(12))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var hintState: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.5))
            Text(lastQuery.isEmpty ? "输入关键词开始搜索 · 长按结果可喜欢/入队" : "「\(lastQuery)」没有结果")
                .font(.soda(12.5, .medium))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    /// 这个插件当前是否在筛选范围里（没选任何插件时视为全选）
    private func isPicked(_ plugin: MFPlugin) -> Bool {
        filterPlugins.isEmpty || filterPlugins.contains(plugin.id)
    }

    private func row(_ hit: MusicFreeEngine.MFSearchHit) -> some View {
        let music = hit.music
        return Button {
            play(hit)
        } label: {
            HStack(spacing: 12) {
                cover(music)

                VStack(alignment: .leading, spacing: 4) {
                    Text(music.title)
                        .font(.soda(14.5, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(music.artist.isEmpty ? "未知歌手" : music.artist)
                            .font(.soda(11.5))
                            .foregroundStyle(Soda.textTertiary)
                            .lineLimit(1)
                        if !music.album.isEmpty {
                            Text("· \(music.album)")
                                .font(.soda(11))
                                .foregroundStyle(Soda.textTertiary.opacity(0.7))
                                .lineLimit(1)
                        }
                        Text(hit.pluginName)
                            .font(.soda(9, .bold))
                            .foregroundStyle(Soda.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Soda.accent.opacity(0.12)))
                    }
                }

                Spacer(minLength: 6)

                if player.likedIDs.contains(songID(for: music)) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Soda.like)
                }

                if playingID == music.id {
                    ProgressView().tint(Soda.accent).scaleEffect(0.7)
                } else {
                    Text(music.duration > 0 ? TimeFmt.mmss(music.duration) : "")
                        .font(.soda(11, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Soda.textTertiary.opacity(0.7))
                    Image(systemName: "play.circle")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(Soda.textSecond)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                let song = register(music)
                player.toggleLike(song)
            } label: {
                Label(player.likedIDs.contains(songID(for: music)) ? "取消喜欢" : "喜欢",
                      systemImage: "heart")
            }

            Button {
                player.enqueue(register(music))
            } label: {
                Label("加入播放队列", systemImage: "text.badge.plus")
            }
        }
    }

    private func cover(_ music: MFMusic) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: MFBridge.paletteColors(for: music.title),
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            if let artwork = music.artwork, let url = URL(string: artwork) {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
            }
        }
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Soda.ink(0.08), lineWidth: 0.6)
        )
    }

    // MARK: 动作

    private func search() {
        let query = keyword.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }

        lastQuery = query
        isSearching = true
        results = []

        Task {
            let outcome = await MusicFreeEngine.shared.searchAll(keyword: query)
            var hits = outcome.hits
            if !filterPlugins.isEmpty {
                hits = hits.filter { filterPlugins.contains($0.pluginID) }
            }
            results = hits
            if hits.isEmpty, let first = outcome.failures.first {
                errorText = "\(first.name)：\(first.message)"
            }
            isSearching = false
        }
    }

    private func play(_ hit: MusicFreeEngine.MFSearchHit) {
        let music = hit.music
        playingID = music.id
        let pluginName = hit.pluginName

        Task {
            do {
                let source = try await MusicFreeEngine.shared.mediaSource(
                    pluginID: hit.pluginID,
                    music: music
                )
                let song = register(music, pluginID: hit.pluginID)
                player.playExternal(song, url: source.url, headers: source.headers)
            } catch {
                if MFAccountStore.looksLikeExpired(error.localizedDescription) {
                    MFAccountStore.shared.markExpired(hit.pluginID)
                    errorText = "\(pluginName) 登录已过期，请重新登录"
                } else {
                    errorText = error.localizedDescription
                }
            }
            playingID = nil
        }
    }

    private func songID(for music: MFMusic) -> String { MFBridge.songID(for: music) }

    /// 注册进外部库：这样喜欢 / 历史 / 队列都能反查到它，重播还能重新解析
    @discardableResult
    private func register(_ music: MFMusic, pluginID: String? = nil) -> Song {
        MFBridge.register(music, pluginID: pluginID ?? currentPlugin?.id)
    }

    /// 进页面时顺手验一下已存账号，失效的打个标记（列表里显红色）
    private func verifyAccounts() async {
        for plugin in engine.plugins where accounts.isLoggedIn(plugin.id) {
            let valid = await MusicFreeEngine.shared.verifyAccount(pluginID: plugin.id)
            if !valid {
                accounts.markExpired(plugin.id)
            } else {
                accounts.clearExpired(plugin.id)
            }
        }
    }

    private func importFromURL() {
        let link = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !link.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.15)) { isImporting = true }

        Task {
            do {
                let plugin = try await MusicFreeEngine.shared.importPlugin(fromRemote: link)
                selectedPluginID = plugin.id
                results = []
                player.show(toast: "已导入 \(plugin.name) \(plugin.version)")
            } catch {
                errorText = error.localizedDescription
            }
            withAnimation(.easeInOut(duration: 0.15)) { isImporting = false }
            urlText = ""
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            errorText = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            Task {
                withAnimation(.easeInOut(duration: 0.15)) { isImporting = true }
                do {
                    let plugin = try await MusicFreeEngine.shared.importPlugin(from: url)
                    selectedPluginID = plugin.id
                    results = []
                    player.show(toast: "已导入 \(plugin.name) \(plugin.version)")
                } catch {
                    errorText = error.localizedDescription
                }
                withAnimation(.easeInOut(duration: 0.15)) { isImporting = false }
            }
        }
    }
}
