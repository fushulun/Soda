//
//  QueueSheet.swift
//  播放队列：整条队列一起拖
//
//  List + .onMove / .onDelete：长按任意一行就能拖，可以拖到"当前播放"上面去；
//  当前播放那一行用 moveDisabled 锁住（不然一拖就把自己的位置搞乱）。
//  点右上角「排序」可以进编辑态，右侧出现拖拽把手。
//

import SwiftUI

struct QueueSheet: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var editMode: EditMode = .inactive

    private var upNext: [Song] { player.upNext }

    private var remainTime: TimeInterval {
        upNext.reduce(0) { $0 + $1.duration }
    }

    private let rowInsets = EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16)

    var body: some View {
        VStack(spacing: 0) {
            header
            list
        }
        .background(Soda.bgElevated.ignoresSafeArea())
    }

    // MARK: 头部

    private var header: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("播放队列")
                        .font(.soda(16, .bold))
                        .foregroundStyle(Soda.textPrimary)
                    Text("共 \(player.queue.count) 首 · 待播 \(upNext.count) 首 · 约 \(Int(remainTime / 60)) 分钟")
                        .font(.soda(10.5, .medium))
                        .foregroundStyle(Soda.textTertiary)
                }

                Spacer(minLength: 4)

                Button {
                    player.cycleRepeatMode()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: player.repeatMode.icon)
                            .font(.system(size: 10, weight: .bold))
                        Text(player.repeatMode.name)
                            .font(.soda(10.5, .semibold))
                    }
                    .foregroundStyle(Soda.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Soda.accent.opacity(0.12)))
                }
                .buttonStyle(BounceButtonStyle())

                if !upNext.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            editMode = editMode == .active ? .inactive : .active
                        }
                    } label: {
                        Text(editMode == .active ? "完成" : "排序")
                            .font(.soda(11.5, .semibold))
                            .foregroundStyle(editMode == .active ? Soda.accent : Soda.textSecond)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Soda.ink(0.08)))
                    }
                    .buttonStyle(BounceButtonStyle())
                }

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Soda.textSecond)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Soda.ink(0.08)))
                }
                .buttonStyle(BounceButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            Divider().overlay(Soda.divider)
        }
    }

    // MARK: 列表

    private var list: some View {
        List {
            Section {
                if player.queue.isEmpty {
                    emptyRow
                        .listRowBackground(Color.clear)
                        .listRowInsets(rowInsets)
                        .listRowSeparator(.hidden)
                        .moveDisabled(true)
                } else {
                    ForEach(player.queue) { song in
                        queueRow(song)
                    }
                    .onMove { source, destination in
                        player.moveQueue(from: source, to: destination)
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { player.queue[$0].id }
                        for id in ids { player.removeFromQueue(id: id) }
                    }
                }
            } header: {
                HStack {
                    sectionTitle("队列 · 长按拖动重排")
                    Spacer()
                    if !upNext.isEmpty {
                        Button {
                            player.clearUpNext()
                        } label: {
                            Text("清空待播")
                                .font(.soda(11.5, .medium))
                                .foregroundStyle(Soda.textSecond)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: player.queue)
    }

    @ViewBuilder
    private func queueRow(_ song: Song) -> some View {
        let isCurrent = song.id == player.currentSong?.id
        row(song, isCurrent: isCurrent)
            .listRowBackground(Color.clear)
            .listRowInsets(rowInsets)
            .listRowSeparator(.hidden)
            .moveDisabled(isCurrent)
            .deleteDisabled(isCurrent)
    }

    // MARK: 区块标题

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.soda(12, .semibold))
            .foregroundStyle(Soda.textTertiary)
            .textCase(nil)
            .padding(.leading, 4)
    }

    private var emptyRow: some View {
        VStack(spacing: 8) {
            Image(systemName: "list.bullet.indent")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("队列里没有别的歌了")
                .font(.soda(12.5, .medium))
                .foregroundStyle(Soda.textTertiary)
            Text("去首页再挑几首吧")
                .font(.soda(11))
                .foregroundStyle(Soda.textTertiary.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    // MARK: 单行

    private func row(_ song: Song, isCurrent: Bool) -> some View {
        Button {
            if isCurrent {
                player.toggle()
            } else {
                player.play(song)
            }
        } label: {
            HStack(spacing: 12) {
                CoverArt(song: song, size: 42, corner: 10, showSymbol: !isCurrent)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(song.title)
                            .font(.soda(14, .semibold))
                            .foregroundStyle(isCurrent ? Soda.accent : Soda.textPrimary)
                            .lineLimit(1)
                        if isCurrent {
                            Text("播放中")
                                .font(.soda(9, .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Soda.accent))
                        }
                    }
                    Text(song.artist)
                        .font(.soda(11.5))
                        .foregroundStyle(Soda.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if isCurrent {
                    PlayingBars(active: player.isPlaying, height: 13)
                } else {
                    Text(TimeFmt.mmss(song.duration))
                        .font(.soda(11, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Soda.textTertiary.opacity(0.7))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                player.playNext(song)
            } label: {
                Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button(role: .destructive) {
                player.removeFromQueue(id: song.id)
            } label: {
                Label("从队列移除", systemImage: "minus.circle")
            }
        }
    }
}
