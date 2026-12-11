//
//  SourcesScreen.swift
//  音源管理：导入 .js 自定义源 / 启停 / 选当前 / 测试 / 删除
//

import SwiftUI
import UniformTypeIdentifiers

struct SourcesScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var engine = JSSourceEngine.shared
    @ObservedObject private var linkCache = LinkCache.shared
    @ObservedObject private var latency = SourceLatencyStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showImporter = false
    @State private var showImportOptions = false
    @State private var showURLInput = false
    @State private var urlText = ""
    @State private var isImporting = false
    @State private var alertText: String?
    @State private var testingID: String?
    @State private var showDebug = false
    @State private var isMeasuring = false
    @State private var searchSource: JSSource?

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    list
                    footnote
                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.item],
                      allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .confirmationDialog("导入音源", isPresented: $showImportOptions, titleVisibility: .visible) {
            Button("从文件导入 .js") { showImporter = true }
            Button("从链接导入") {
                urlText = ""
                showURLInput = true
            }
            if !engine.hasDemoSource {
                Button("试用内置示例源") { installDemo() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("链接形如 https://raw.githubusercontent.com/.../latest.js\n示例源只有 1 个平台、返回固定直链，用来试协议用的。")
        }
        .alert("从链接导入", isPresented: $showURLInput) {
            TextField("https://.../latest.js", text: $urlText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("取消", role: .cancel) { urlText = "" }
            Button("导入") { importFromURL() }
        }
        .onChange(of: player.isPlayerPresented) { _, presented in
            // 调试台试听会打开全屏播放器，这里顺手把音源页收掉，别挡住播放页
            if presented { dismiss() }
        }
        .sheet(item: $searchSource) { source in
            LXSearchScreen(sourceID: source.id)
                .environmentObject(player)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .sheet(isPresented: $showDebug) {
            SourceDebugView()
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .alert("提示", isPresented: Binding(
            get: { alertText != nil },
            set: { if !$0 { alertText = nil } }
        )) {
            Button("好", role: .cancel) { alertText = nil }
        } message: {
            Text(alertText ?? "")
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
            GlassCircleButton(icon: "plus", size: 36) { showImporter = true }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("音源管理")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)

            Text("导入 .js 自定义音源（洛雪 LX 协议）。没直链的歌会交给它解析出播放地址。")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .lineSpacing(3)

            HStack(spacing: 10) {
                Button {
                    showImportOptions = true
                } label: {
                    HStack(spacing: 6) {
                        if isImporting {
                            ProgressView().tint(.black).scaleEffect(0.65)
                        } else {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 12, weight: .bold))
                        }
                        Text(isImporting ? "导入中…" : "导入 js 文件").font(.soda(13.5, .bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.accent))
                    .shadow(color: Soda.accent.opacity(0.3), radius: 12, y: 4)
                }
                .buttonStyle(BounceButtonStyle())

                Button {
                    measureLatency()
                } label: {
                    HStack(spacing: 5) {
                        if isMeasuring {
                            ProgressView().tint(Soda.textSecond).scaleEffect(0.6)
                        } else {
                            Image(systemName: "speedometer").font(.system(size: 12, weight: .semibold))
                        }
                        Text(isMeasuring ? "测速中…" : "测速").font(.soda(13, .semibold))
                    }
                    .foregroundStyle(Soda.textSecond)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.ink(0.07)))
                    .overlay(Capsule().strokeBorder(Soda.ink(0.07), lineWidth: 0.6))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(engine.sources.isEmpty || isMeasuring)
                .opacity(engine.sources.isEmpty || isMeasuring ? 0.45 : 1)

                Button {
                    showDebug = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "ladybug").font(.system(size: 12, weight: .semibold))
                        Text("调试台").font(.soda(13, .semibold))
                    }
                    .foregroundStyle(Soda.textSecond)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.ink(0.07)))
                    .overlay(Capsule().strokeBorder(Soda.ink(0.07), lineWidth: 0.6))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(engine.sources.isEmpty)
                .opacity(engine.sources.isEmpty ? 0.45 : 1)
            }
            .padding(.top, 4)

            if let active = engine.activeSource {
                HStack(spacing: 5) {
                    Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold))
                    Text("当前音源：\(active.name)").font(.soda(11, .medium))
                }
                .foregroundStyle(Soda.accent)
                .padding(.top, 2)
            } else {
                Text("当前没有启用任何音源，播放会走演示时钟")
                    .font(.soda(11, .medium))
                    .foregroundStyle(Soda.textTertiary)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 18)
    }

    // MARK: 列表

    @ViewBuilder
    private var list: some View {
        if engine.sources.isEmpty {
            emptyState
        } else {
            VStack(spacing: 10) {
                ForEach(engine.sources) { source in
                    card(source)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "shippingbox")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("还没有导入音源")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("点右上角 + 选一个 .js 文件\n支持洛雪 LX 的 on(EVENT_NAMES.request) 协议")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private func card(_ source: JSSource) -> some View {
        let isActive = engine.activeSourceID == source.id

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(source.enabled ? Soda.brandGradient
                              : LinearGradient(colors: [Soda.surfaceHi, Soda.surfaceHi],
                                               startPoint: .top, endPoint: .bottom))
                        .frame(width: 38, height: 38)
                    Image(systemName: "curlybraces")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(source.enabled ? .black.opacity(0.75) : Soda.textTertiary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(source.name)
                            .font(.soda(14.5, .bold))
                            .foregroundStyle(Soda.textPrimary)
                            .lineLimit(1)

                        if isActive {
                            Text("使用中")
                                .font(.soda(9, .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Soda.accent))
                        }
                    }

                    HStack(spacing: 6) {
                        Text(subtitle(source))
                            .font(.soda(10.5))
                            .foregroundStyle(Soda.textTertiary)
                            .lineLimit(1)

                        if let ms = latency.samples["lx:\(source.id)"] {
                            Text(ms >= 1000 ? String(format: "%.1fs", Double(ms) / 1000) : "\(ms)ms")
                                .font(.soda(9.5, .bold))
                                .foregroundStyle(ms < 800 ? Soda.accent : Soda.star)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Soda.ink(0.06)))
                        }
                    }

                    if !source.desc.isEmpty {
                        Text(source.desc)
                            .font(.soda(11))
                            .foregroundStyle(Soda.textSecond)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 4)

                Toggle("", isOn: Binding(
                    get: { source.enabled },
                    set: { engine.setEnabled(source.id, $0) }
                ))
                .labelsHidden()
                .tint(Soda.accent)
                .scaleEffect(0.86)
            }

            if let caps = source.capabilities, !caps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(caps) { cap in
                            HStack(spacing: 4) {
                                Text(cap.name)
                                    .font(.soda(10, .semibold))
                                    .foregroundStyle(Soda.textSecond)
                                Text(cap.qualities.prefix(2).joined(separator: "/"))
                                    .font(.soda(9.5))
                                    .foregroundStyle(Soda.textTertiary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Soda.ink(0.05)))
                        }
                    }
                    .padding(.vertical, 1)
                }
            }

            HStack(spacing: 8) {
                if source.capabilities?.contains(where: { $0.actions.contains("search") }) == true {
                    smallButton(icon: "magnifyingglass", title: "搜歌") {
                        searchSource = source
                    }
                }

                smallButton(icon: "waveform", title: testingID == source.id ? "测试中…" : "测试") {
                    runTest(source)
                }
                .disabled(testingID != nil)

                smallButton(icon: isActive ? "checkmark" : "bolt", title: isActive ? "当前" : "设为当前") {
                    engine.setActive(source.id)
                    player.show(toast: "已切换到 \(source.name)")
                }

                Spacer()

                Button {
                    engine.remove(source.id)
                    player.show(toast: "已删除 \(source.name)")
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Soda.textTertiary)
                        .frame(width: 30, height: 28)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .sodaCard()
        .opacity(source.enabled ? 1 : 0.7)
    }

    private func subtitle(_ source: JSSource) -> String {
        var parts: [String] = []
        if !source.author.isEmpty { parts.append(source.author) }
        if !source.version.isEmpty { parts.append("v\(source.version)") }
        parts.append(source.enabled ? "已启用" : "已停用")
        return parts.joined(separator: " · ")
    }

    private func smallButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
                Text(title).font(.soda(11.5, .medium))
            }
            .foregroundStyle(Soda.textSecond)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Soda.ink(0.06)))
            .overlay(Capsule().strokeBorder(Soda.ink(0.06), lineWidth: 0.6))
        }
        .buttonStyle(BounceButtonStyle())
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 12) {
            if linkCache.count > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Soda.accent)
                    Text("已缓存 \(linkCache.count) 条直链")
                        .font(.soda(11, .medium))
                        .foregroundStyle(Soda.textSecond)
                    Spacer()
                    Button {
                        linkCache.clear()
                        player.show(toast: "已清除直链缓存")
                    } label: {
                        Text("清除")
                            .font(.soda(11, .semibold))
                            .foregroundStyle(Soda.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Soda.ink(0.05)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(Soda.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 18)
            }

            Text("协议要点：脚本执行时可拿到 globalThis.lx，用 lx.on(lx.EVENT_NAMES.request, fn) 注册处理器；\nApp 会以 { source, action: 'musicUrl', info: { musicInfo, type } } 调用，返回直链字符串或 Promise。\n\n调试台解析出的直链可以存给某首歌，但平台的链有时效，过期要重新解析。")
                .font(.soda(10.5))
                .foregroundStyle(Soda.textTertiary)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 22)
        }
        .padding(.top, 22)
    }

    // MARK: 动作

    private func importFromURL() {
        let link = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !link.isEmpty else { return }
        isImporting = true

        Task {
            do {
                let source = try await JSSourceEngine.shared.importSource(fromRemote: link)
                player.show(toast: "已导入 \(source.name)")
            } catch {
                alertText = error.localizedDescription
            }
            isImporting = false
            urlText = ""
        }
    }

    private func installDemo() {
        do {
            let source = try JSSourceEngine.shared.installDemoSource()
            player.show(toast: "示例源已安装：\(source.name)")
        } catch {
            alertText = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            alertText = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let source = try JSSourceEngine.shared.importSource(from: url)
                player.show(toast: "已导入 \(source.name)")
            } catch {
                alertText = error.localizedDescription
            }
        }
    }

    /// 对每个启用的音源各问一次真实直链，结果记进 SourceLatencyStore 供排序用
    private func measureLatency() {
        guard let song = player.currentSong ?? (songWithInfo()) else {
            player.show(toast: "先播一首歌再测速")
            return
        }
        isMeasuring = true
        Task {
            let outcome = await PlaybackSourceResolver.measureAll(song: song,
                                                                 quality: PlaybackSettings.shared.quality)
            isMeasuring = false
            let ok = outcome.values.compactMap { $0 }
            if ok.isEmpty {
                player.show(toast: "这次一个源都没测通（多半是缺少歌曲 ID）")
            } else {
                let best = ok.min() ?? 0
                player.show(toast: "\(ok.count) 个源可用，最快 \(best)ms")
            }
        }
    }

    /// 兜底：队列里找一首带 musicInfo 的歌来测
    private func songWithInfo() -> Song? {
        player.allSongs.first { $0.jsMusicInfo != nil }
    }

    private func runTest(_ source: JSSource) {
        testingID = source.id
        let song = player.currentSong ?? MockData.songs[0]

        Task {
            let result = await JSSourceEngine.shared.test(song)
            testingID = nil
            switch result {
            case .success(let url):
                alertText = "解析成功：\n\(url)"
            case .failure(let error):
                alertText = "解析失败：\n\(error.localizedDescription)"
            }
        }
    }
}
