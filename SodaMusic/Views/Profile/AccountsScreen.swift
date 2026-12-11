//
//  AccountsScreen.swift
//  多平台账号管理：一个页面看所有已导入平台的登录状态
//

import SwiftUI

struct AccountsScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var engine = MusicFreeEngine.shared
    @ObservedObject private var accounts = MFAccountStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var editingPlugin: MFPlugin?
    @State private var showLogoutAll = false

    private var loggedInCount: Int {
        engine.plugins.filter { accounts.isLoggedIn($0.id) }.count
    }

    private var expiredCount: Int {
        engine.plugins.filter { accounts.isExpired($0.id) }.count
    }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    summary

                    if engine.plugins.isEmpty {
                        emptyState
                    } else {
                        list
                        if loggedInCount > 0 { logoutAllButton }
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .sheet(item: $editingPlugin) { plugin in
            MFAccountSheet(plugin: plugin)
                .presentationDetents([.fraction(0.72), .large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .alert("退出全部账号？", isPresented: $showLogoutAll) {
            Button("取消", role: .cancel) {}
            Button("全部退出", role: .destructive) {
                accounts.clearAll()
                for plugin in engine.plugins { engine.invalidateRuntime(plugin.id) }
                player.show(toast: "已退出全部平台")
            }
        } message: {
            Text("会清掉所有平台的登录态和 Cookie，下次要重新扫码。")
        }
    }

    // MARK: 顶栏 / 头部

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("账号管理")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text("每个平台单独登录，登录后能拿高码率和私人歌单")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    private var summary: some View {
        HStack(spacing: 10) {
            statPill(title: "已导入", value: "\(engine.plugins.count)", tint: Soda.textSecond)
            statPill(title: "已登录", value: "\(loggedInCount)", tint: Soda.accent)
            if expiredCount > 0 {
                statPill(title: "已过期", value: "\(expiredCount)", tint: Soda.star)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    private func statPill(title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Text(value)
                .font(.soda(13, .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
            Text(title)
                .font(.soda(10.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Soda.ink(0.05)))
    }

    // MARK: 列表

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(engine.plugins) { plugin in
                row(plugin)
                if plugin.id != engine.plugins.last?.id {
                    Divider().overlay(Soda.divider).padding(.leading, 68)
                }
            }
        }
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
    }

    private func row(_ plugin: MFPlugin) -> some View {
        let account = accounts.account(for: plugin.id)
        let loggedIn = accounts.isLoggedIn(plugin.id)
        let expired = accounts.isExpired(plugin.id)
        let palette = platformTint(plugin.platform)

        return Button {
            editingPlugin = plugin
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [palette.0, palette.0.opacity(0.55)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: palette.1)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(plugin.name)
                            .font(.soda(13.5, .semibold))
                            .foregroundStyle(Soda.textPrimary)
                        if expired {
                            Text("过期")
                                .font(.soda(8.5, .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Soda.star))
                        }
                    }

                    Text(statusText(plugin: plugin, account: account, loggedIn: loggedIn, expired: expired))
                        .font(.soda(10.5))
                        .foregroundStyle(expired ? Soda.star.opacity(0.9) : Soda.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(loggedIn ? (expired ? "重登" : "管理") : "登录")
                    .font(.soda(11.5, .bold))
                    .foregroundStyle(loggedIn && !expired ? Soda.textSecond : .black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(loggedIn && !expired ? Soda.ink(0.06) : Soda.accent))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if loggedIn {
                Button(role: .destructive) {
                    accounts.logout(plugin.id)
                    engine.invalidateRuntime(plugin.id)
                    player.show(toast: "已退出 \(plugin.name)")
                } label: {
                    Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
            Button {
                editingPlugin = plugin
            } label: {
                Label(plugin.name, systemImage: "person.crop.circle")
            }
        }
    }

    private func statusText(plugin: MFPlugin,
                            account: MFAccount?,
                            loggedIn: Bool,
                            expired: Bool) -> String {
        if expired { return "登录态已失效，点右侧重新扫码" }
        guard loggedIn else { return "未登录 · \(plugin.platform)" }
        let name = account?.nickname ?? "已登录"
        if let at = account?.loggedInAt {
            return "\(name) · \(TimeFmt.relative(at))登录"
        }
        return name
    }

    private func platformTint(_ platform: String) -> (Color, String) {
        switch platform.lowercased() {
        case "netease", "wy":  return (Color(hex: 0xE23B3B), "music.note")
        case "qq", "tx":       return (Color(hex: 0x31C27C), "music.note.list")
        case "kugou", "kg":    return (Color(hex: 0x2CA9E1), "waveform")
        case "kuwo", "kw":     return (Color(hex: 0xFF8A00), "dot.radiowaves.left.and.right")
        case "migu", "mg":     return (Color(hex: 0x6C5CE7), "antenna.radiowaves.left.and.right")
        case "qishui":         return (Color(hex: 0x3BE87B), "drop.fill")
        default:               return (Color(hex: 0x7B5CFF), "puzzlepiece.extension")
        }
    }

    // MARK: 其他

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("还没有导入任何平台")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("去「MusicFree 插件」导入 .js，导入后这里就能分别登录")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    private var logoutAllButton: some View {
        Button {
            showLogoutAll = true
        } label: {
            Text("退出全部平台")
                .font(.soda(12.5, .semibold))
                .foregroundStyle(Soda.like)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Soda.ink(0.04)))
        }
        .buttonStyle(BounceButtonStyle())
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }
}
