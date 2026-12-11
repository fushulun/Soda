//
//  CommentStore.swift
//  评论分页 + 回复层级
//
//  没有后端，就用 MockData.commentPage(page:) 假装在拉接口：
//  每页 8 条、每页 sleep 380ms，翻到第 4 页就说"到底了"。
//  真接接口时把 loadMore() 里的 sleep 换成 URLSession 即可，UI 一行不用改。
//

import Foundation
import SwiftUI

@MainActor
final class CommentStore: ObservableObject {

    @Published private(set) var comments: [SongComment] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasMore = true
    @Published private(set) var total = 0

    private var page = 0
    private var songID: String?
    private let pageSize = 8
    private let maxPages = 4

    // MARK: 首次加载

    func start(with song: Song) async {
        guard songID != song.id else { return }
        songID = song.id
        page = 0
        comments = []
        hasMore = true
        total = song.commentBase
        await loadMore()
    }

    // MARK: 翻页

    func loadMore() async {
        guard !isLoading, hasMore, songID != nil else { return }
        isLoading = true

        // 假装在请求（真接接口就把这里换成 await api.comments(page: page)）
        try? await Task.sleep(nanoseconds: 380_000_000)

        guard !Task.isCancelled else {
            isLoading = false
            return
        }

        comments.append(contentsOf: MockData.commentPage(page, pageSize: pageSize))
        page += 1
        hasMore = page < maxPages
        isLoading = false
    }

    // MARK: 互动

    func toggleLike(_ id: UUID) {
        mutate(id) { comment in
            comment.isLiked.toggle()
            comment.likes += comment.isLiked ? 1 : -1
        }
    }

    func toggleReplies(_ id: UUID) {
        mutate(id) { $0.isExpanded.toggle() }
    }

    /// 发布：target 为空 = 一级评论；不为空 = 回复某条
    func post(_ text: String, replyingTo target: SongComment?) {
        let mine = SongComment(
            user: "我",
            text: text,
            likes: 0,
            timeAgo: "刚刚",
            avatarHue: Soda.accent,
            replyTo: target?.user
        )

        if let target {
            mutate(target.id) { comment in
                comment.replies.append(mine)
                comment.isExpanded = true
            }
        } else {
            comments.insert(mine, at: 0)
            total += 1
        }
    }

    // MARK: 工具

    /// 一级评论和它的回复都可能是操作目标
    private func mutate(_ id: UUID, _ body: (inout SongComment) -> Void) {
        if let index = comments.firstIndex(where: { $0.id == id }) {
            body(&comments[index])
            return
        }
        for i in comments.indices {
            if let j = comments[i].replies.firstIndex(where: { $0.id == id }) {
                body(&comments[i].replies[j])
                return
            }
        }
    }
}
