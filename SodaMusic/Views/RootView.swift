//
//  RootView.swift
//  根容器：标签页 + 悬浮 TabBar + MiniPlayer + 全屏播放器 + Toast
//

import SwiftUI

enum SodaTab: String, CaseIterable, Identifiable {
    case feed, discover, profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feed:     return "首页"
        case .discover: return "发现"
        case .profile:  return "我的"
        }
    }

    var icon: String {
        switch self {
        case .feed:     return "play.square.stack"
        case .discover: return "safari"
        case .profile:  return "person"
        }
    }

    var activeIcon: String {
        switch self {
        case .feed:     return "play.square.stack.fill"
        case .discover: return "safari.fill"
        case .profile:  return "person.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @State private var tab: SodaTab = .feed

    var body: some View {
        ZStack(alignment: .bottom) {
            Soda.bg.ignoresSafeArea()

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            bottomStack

            toastView

            if player.isPlayerPresented {
                PlayerScreen()
                    .zIndex(20)
                    .transition(.move(edge: .bottom))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sodaOpenProfile)) { _ in
            tab = .profile
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.87), value: player.isPlayerPresented)
        .preferredColorScheme(player.appearance.colorScheme)
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .feed:
            FeedScreen()
        case .discover:
            SearchScreen(isModal: false)
        case .profile:
            ProfileScreen()
        }
    }

    private var bottomStack: some View {
        VStack(spacing: 8) {
            if player.currentSong != nil, tab != .feed {
                MiniPlayerBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            SodaTabBar(tab: $tab)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 2)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: player.currentSong?.id)
    }

    @ViewBuilder
    private var toastView: some View {
        if let text = player.toast {
            Text(text)
                .font(.soda(13, .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Capsule().fill(Color.black.opacity(0.72)))
                .overlay(Capsule().strokeBorder(Soda.ink(0.12), lineWidth: 0.6))
                .shadow(color: .black.opacity(0.4), radius: 18, y: 6)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .allowsHitTesting(false)
                .frame(maxHeight: .infinity, alignment: .center)
                .padding(.bottom, 60)
        }
    }
}

// MARK: - 悬浮 TabBar

struct SodaTabBar: View {
    @Binding var tab: SodaTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SodaTab.allCases) { item in
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                        tab = item
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab == item ? item.activeIcon : item.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .symbolEffect(.bounce, value: tab == item)
                        Text(item.title)
                            .font(.soda(9.5, .semibold))
                    }
                    .foregroundStyle(tab == item ? Soda.accent : Soda.ink(0.42))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(BounceButtonStyle())
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .glassPill(corner: 24)
    }
}

// MARK: - MiniPlayer

struct MiniPlayerBar: View {
    @EnvironmentObject private var player: AudioPlayerManager

    var body: some View {
        if let song = player.currentSong {
            HStack(spacing: 10) {
                CoverArt(song: song, size: 38, corner: 11, showSymbol: false)

                VStack(alignment: .leading, spacing: 1) {
                    MarqueeText(text: song.title, font: .soda(13, .semibold))
                        .frame(height: 17)
                    Text(song.artist)
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.ink(0.45))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Soda.textPrimary)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(BounceButtonStyle())

                Button { player.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Soda.ink(0.72))
                        .frame(width: 30, height: 34)
                }
                .buttonStyle(BounceButtonStyle())
            }
            .padding(.leading, 8)
            .padding(.trailing, 8)
            .padding(.vertical, 7)
            .glassPill(corner: 18)
            .overlay(alignment: .bottom) {
                GeometryReader { g in
                    Capsule()
                        .fill(Soda.accent)
                        .frame(width: max(0, g.size.width * player.progress), height: 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 2)
                .padding(.horizontal, 12)
                .padding(.bottom, 1)
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onTapGesture { player.isPlayerPresented = true }
        }
    }
}
