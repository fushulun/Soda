//
//  CommentsSheet.swift
//  评论半屏弹层：分页加载 + 二级回复 + 点赞
//

import SwiftUI

struct CommentsSheet: View {
    let song: Song

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @StateObject private var store = CommentStore()
    @State private var draft: String = ""
    @State private var replyTarget: SongComment?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            list
        }
        .background(Soda.bgElevated.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { inputBar }
        .task { await store.start(with: song) }
    }

    // MARK: 头部

    private var header: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack(spacing: 8) {
                Text("\(TimeFmt.count(store.total)) 条评论")
                    .font(.soda(15, .semibold))
                    .foregroundStyle(Soda.textPrimary)

                Text(store.hasMore ? "· 已加载 \(store.comments.count)" : "· 已全部加载")
                    .font(.soda(11, .medium))
                    .foregroundStyle(Soda.ink(0.3))

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Soda.ink(0.7))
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
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(store.comments) { comment in
                    CommentThreadRow(comment: comment, store: store) { target in
                        replyTarget = target
                        focused = true
                    }
                    Divider()
                        .overlay(Soda.divider)
                        .padding(.leading, 66)
                }

                footer
            }
            .padding(.bottom, 14)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private var footer: some View {
        if store.isLoading {
            HStack(spacing: 8) {
                ProgressView().tint(Soda.ink(0.45))
                Text("加载中…")
                    .font(.soda(12))
                    .foregroundStyle(Soda.ink(0.3))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        } else if store.hasMore {
            Button {
                Task { await store.loadMore() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 12, weight: .semibold))
                    Text("加载更多评论")
                        .font(.soda(13, .medium))
                }
                .foregroundStyle(Soda.ink(0.55))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            }
            .buttonStyle(BounceButtonStyle())
        } else {
            Text("— 到底了 —")
                .font(.soda(11))
                .foregroundStyle(Soda.ink(0.22))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        }
    }

    // MARK: 输入区

    private var inputBar: some View {
        VStack(spacing: 0) {
            if let target = replyTarget {
                HStack(spacing: 6) {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text("回复 @\(target.user)")
                        .font(.soda(11.5, .medium))
                    Text(target.text)
                        .font(.soda(11))
                        .foregroundStyle(Soda.ink(0.4))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        replyTarget = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(Soda.accent)
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(Soda.accent.opacity(0.10))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            HStack(spacing: 10) {
                AvatarCircle(name: "我", color: Soda.accent, size: 32, ring: false)

                TextField(replyTarget == nil ? "说点什么…" : "回复 @\(replyTarget?.user ?? "")…",
                          text: $draft,
                          axis: .vertical)
                    .font(.soda(14))
                    .foregroundStyle(Soda.textPrimary)
                    .focused($focused)
                    .lineLimit(1...3)
                    .submitLabel(.send)
                    .onSubmit(send)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Soda.ink(0.08)))
                    .overlay(Capsule().strokeBorder(Soda.ink(0.08), lineWidth: 0.6))

                Button(action: send) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(canSend ? .black : Soda.ink(0.35))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(canSend ? Soda.accent : Soda.ink(0.1)))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(!canSend)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider().overlay(Soda.divider) }
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            store.post(text, replyingTo: replyTarget)
            replyTarget = nil
        }
        draft = ""
        focused = false
        player.show(toast: "评论已发布")
    }
}

// MARK: - 一层评论 + 它的回复

struct CommentThreadRow: View {
    let comment: SongComment
    @ObservedObject var store: CommentStore
    var onReply: (SongComment) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CommentBody(comment: comment, isReply: false) {
                store.toggleLike(comment.id)
            } onReply: {
                onReply(comment)
            }

            if !comment.replies.isEmpty {
                if comment.isExpanded {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(comment.replies) { reply in
                            CommentBody(comment: reply, isReply: true) {
                                store.toggleLike(reply.id)
                            } onReply: {
                                onReply(reply)
                            }
                        }

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.toggleReplies(comment.id)
                            }
                        } label: {
                            Text("收起回复")
                                .font(.soda(11.5, .medium))
                                .foregroundStyle(Soda.ink(0.35))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.leading, 58)
                    .padding(.trailing, 20)
                    .padding(.bottom, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.toggleReplies(comment.id)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Rectangle()
                                .fill(Soda.accent.opacity(0.55))
                                .frame(width: 18, height: 1)
                            Text("展开 \(comment.replies.count) 条回复")
                                .font(.soda(11.5, .semibold))
                                .foregroundStyle(Soda.accent.opacity(0.9))
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 58)
                    .padding(.bottom, 12)
                }
            }
        }
    }
}

// MARK: - 单条评论主体（一级 / 二级共用）

struct CommentBody: View {
    let comment: SongComment
    var isReply: Bool = false
    var onLike: () -> Void
    var onReply: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AvatarCircle(name: comment.user,
                         color: comment.avatarHue,
                         size: isReply ? 30 : 38,
                         ring: false)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(comment.user)
                        .font(.soda(isReply ? 11.5 : 12.5, .semibold))
                        .foregroundStyle(Soda.ink(0.55))

                    if let to = comment.replyTo {
                        Text("回复")
                            .font(.soda(10.5))
                            .foregroundStyle(Soda.ink(0.28))
                        Text("@\(to)")
                            .font(.soda(10.5, .medium))
                            .foregroundStyle(Soda.ink(0.38))
                    }
                }

                Text(comment.text)
                    .font(.soda(isReply ? 13 : 14.5))
                    .foregroundStyle(Soda.ink(isReply ? 0.82 : 0.94))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)

                HStack(spacing: 12) {
                    Text(comment.timeAgo)
                        .font(.soda(11, .medium))
                        .foregroundStyle(Soda.ink(0.3))

                    Button(action: onReply) {
                        Text("回复")
                            .font(.soda(11, .medium))
                            .foregroundStyle(Soda.ink(0.3))
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 8)

            Button(action: onLike) {
                VStack(spacing: 3) {
                    Image(systemName: comment.isLiked ? "heart.fill" : "heart")
                        .font(.system(size: isReply ? 13 : 15, weight: .semibold))
                        .foregroundStyle(comment.isLiked ? Soda.like : Soda.ink(0.35))
                        .symbolEffect(.bounce, value: comment.isLiked)
                    Text(TimeFmt.count(max(0, comment.likes)))
                        .font(.soda(10, .medium))
                        .foregroundStyle(Soda.ink(0.35))
                        .contentTransition(.numericText())
                }
                .frame(width: 36)
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(.horizontal, 20)
        .padding(.vertical, isReply ? 8 : 14)
    }
}
