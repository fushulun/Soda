//
//  UserPlaylistsScreen.swift
//  自建歌单：列表 / 详情 / 加入歌单
//

import SwiftUI

// MARK: - 列表

struct UserPlaylistsScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var store = UserPlaylistStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showCreate = false
    @State private var newName = ""
    @State private var renaming: UserPlaylist?
    @State private var renameText = ""
    @State private var selected: UserPlaylist?

    private var allSongs: [Song] { player.allSongs }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header

                    if store.playlists.isEmpty {
                        emptyState
                    } else {
                        list
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .sheet(item: $selected) { playlist in
            UserPlaylistDetailScreen(playlistID: playlist.id)
                .environmentObject(player)
        }
        .alert("新建歌单", isPresented: $showCreate) {
            TextField("歌单名", text: $newName)
            Button("取消", role: .cancel) { newName = "" }
            Button("创建") {
                let created = store.create(name: newName)
                newName = ""
                selected = created
            }
        }
        .alert("重命名", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("歌单名", text: $renameText)
            Button("取消", role: .cancel) { renaming = nil }
            Button("保存") {
                if let target = renaming { store.rename(target.id, to: renameText) }
                renaming = nil
            }
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
            GlassCircleButton(icon: "plus", size: 36) {
                newName = ""
                showCreate = true
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("我的歌单")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text(store.playlists.isEmpty
                 ? "建一个歌单，把本地和在线搜到的歌混着放"
                 : "共 \(store.playlists.count) 个 · 数据存在本地")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("还没有自建歌单")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("右上角 + 新建一个，然后在任何列表里长按歌曲「加入歌单」")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(store.playlists) { playlist in
                row(playlist)
                if playlist.id != store.playlists.last?.id {
                    Divider().overlay(Soda.divider).padding(.leading, 84)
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

    private func row(_ playlist: UserPlaylist) -> some View {
        Button {
            selected = playlist
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: playlist.coverHex.map { Color(hex: $0) },
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Image(systemName: playlist.symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(playlist.name)
                        .font(.soda(14.5, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                        .lineLimit(1)
                    Text("\(playlist.songIDs.count) 首 · \(TimeFmt.relative(playlist.updatedAt))更新")
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Soda.textTertiary.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                renaming = playlist
                renameText = playlist.name
            } label: {
                Label("重命名", systemImage: "pencil")
            }
            Button(role: .destructive) {
                store.delete(playlist.id)
                player.show(toast: "已删除「\(playlist.name)」")
            } label: {
                Label("删除歌单", systemImage: "trash")
            }
        }
    }
}

// MARK: - 详情

struct UserPlaylistDetailScreen: View {
    let playlistID: String

    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var store = UserPlaylistStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var editMode: EditMode = .inactive

    private var playlist: UserPlaylist? { store.playlist(id: playlistID) }
    private var songs: [Song] {
        guard let playlist else { return [] }
        return store.songs(in: playlist, allSongs: player.allSongs)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    actionRow

                    if songs.isEmpty {
                        emptyState
                    } else {
                        list
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
    }

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
            GlassCircleButton(icon: "arrow.up.arrow.down", size: 36) {
                editMode = editMode == .active ? .inactive : .active
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(playlist?.name ?? "歌单")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)

            Text("\(songs.count) 首 · 共 \(TimeFmt.mmss(songs.reduce(0) { $0 + $1.duration }))")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 14)
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                guard let first = songs.first else { return }
                player.play(first, queue: songs)
                player.isPlayerPresented = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                    Text("播放全部").font(.soda(13, .bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 20)
                .padding(.vertical, 11)
                .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(songs.isEmpty)

            Button {
                player.enqueue(contentsOf: songs)
            } label: {
                Text("加入队列")
                    .font(.soda(12.5, .semibold))
                    .foregroundStyle(Soda.textSecond)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.ink(0.06)))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(songs.isEmpty)

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.5))
            Text("这个歌单还是空的")
                .font(.soda(13, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("在歌单 / 搜索结果里长按歌曲 →「加入歌单」")
                .font(.soda(11))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var list: some View {
        List {
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                SongRow(index: index + 1, song: song, queue: songs, showCover: true)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowSeparator(.hidden)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.remove(song.id, from: playlistID)
                        } label: {
                            Label("移出", systemImage: "minus.circle")
                        }
                    }
            }
            .onMove { source, destination in
                store.move(in: playlistID, from: source, to: destination)
            }
            .onDelete { offsets in
                for index in offsets { store.remove(songs[index].id, from: playlistID) }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
        .frame(height: CGFloat(songs.count) * 62 + 20)
        .scrollDisabled(true)
    }
}

// MARK: - 加入歌单

struct AddToPlaylistSheet: View {
    let songID: String

    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var store = UserPlaylistStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showCreate = false
    @State private var newName = ""

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack {
                Text("加入歌单")
                    .font(.soda(16, .bold))
                    .foregroundStyle(Soda.textPrimary)
                Spacer()
                Button {
                    newName = ""
                    showCreate = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                        Text("新建").font(.soda(12, .semibold))
                    }
                    .foregroundStyle(Soda.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            Divider().overlay(Soda.divider)

            if store.playlists.isEmpty {
                Text("还没有自建歌单，点右上角「新建」")
                    .font(.soda(12))
                    .foregroundStyle(Soda.textTertiary)
                    .padding(.vertical, 40)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(store.playlists) { playlist in
                            row(playlist)
                        }
                    }
                }
            }
        }
        .background(Soda.bgElevated.ignoresSafeArea())
        .alert("新建歌单", isPresented: $showCreate) {
            TextField("歌单名", text: $newName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                let created = store.create(name: newName)
                _ = store.add(songID, to: created.id)
                player.show(toast: "已加入「\(created.name)」")
                dismiss()
            }
        }
    }

    private func row(_ playlist: UserPlaylist) -> some View {
        let alreadyIn = store.contains(songID: songID, in: playlist.id)

        return Button {
            guard !alreadyIn else { return }
            _ = store.add(songID, to: playlist.id)
            player.show(toast: "已加入「\(playlist.name)」")
            dismiss()
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: playlist.coverHex.map { Color(hex: $0) },
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 42, height: 42)
                    .overlay(
                        Image(systemName: playlist.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.soda(13.5, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                    Text("\(playlist.songIDs.count) 首")
                        .font(.soda(10))
                        .foregroundStyle(Soda.textTertiary)
                }

                Spacer()

                Image(systemName: alreadyIn ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(alreadyIn ? Soda.accent : Soda.textTertiary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(alreadyIn)
    }
}
