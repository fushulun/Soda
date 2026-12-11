//
//  SodaModels.swift
//  数据模型 + 本地假数据（无网络也能跑满整个 UI）
//

import SwiftUI

// MARK: - 歌词

/// 一个字/一个词的时间戳。接真 LRC 的增强格式（`<00:12.34>` 那种）时，
/// 直接把尖括号里的时间解析成这个结构就行，UI 层不用改。
struct LyricWord: Identifiable, Hashable {
    let id = UUID()
    let text: String
    let time: TimeInterval
}

struct LyricLine: Identifiable, Hashable {
    let id = UUID()
    let time: TimeInterval
    let text: String
    /// 逐字时间戳；为空时 UI 会退化成按行时长均分擦除
    var words: [LyricWord] = []
}

// MARK: - 歌曲

struct Song: Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval

    /// 封面用渐变代替图片，零素材依赖
    let cover: [Color]
    /// 封面上叠加的 SF Symbol 装饰
    let symbol: String

    let tags: [String]
    let likeBase: Int
    let commentBase: Int
    let shareBase: Int
    let lyrics: [LyricLine]

    /// 真机放歌时填本地文件或远端地址；为空则走"演示时钟"
    var audioURL: URL? = nil

    /// 真实专辑图地址；为空则用渐变封面兜底
    var coverURL: URL? = nil

    // MARK: 第三方 JS 音源
    /// 指定用哪个音源解析（为空则用全局启用的那个）
    var jsSourceID: String? = nil
    /// 音源平台标识：kw / tx / wy / kg / mg …
    var jsSourceKey: String? = nil
    /// 传给音源的 musicInfo JSON（真接搜索接口时把整条结果塞进来）
    var jsMusicInfo: String? = nil

    /// 翻译歌词（和主歌词按时间对齐，可能为空）
    var translatedLyrics: [LyricLine] = []

    static func == (lhs: Song, rhs: Song) -> Bool { lhs.id == rhs.id }
}

// MARK: - 评论

struct SongComment: Identifiable, Equatable {
    let id = UUID()
    let user: String
    let text: String
    var likes: Int
    let timeAgo: String
    let avatarHue: Color
    var isLiked: Bool = false
    /// 二级回复
    var replies: [SongComment] = []
    /// 界面上那一层"共 N 条回复"有没有展开
    var isExpanded: Bool = false
    /// 这条是回复谁（回复才有）
    var replyTo: String? = nil
}

extension Song {
    /// 复制一份并替换几个字段（lyrics 是 let，只能整条换）
    func replacing(lyrics: [LyricLine]? = nil, coverURL: URL? = nil) -> Song {
        if let lyrics {
            return Song(id: id, title: title, artist: artist, album: album,
                        duration: duration, cover: cover, symbol: symbol, tags: tags,
                        likeBase: likeBase, commentBase: commentBase, shareBase: shareBase,
                        lyrics: lyrics, audioURL: audioURL,
                        coverURL: coverURL ?? self.coverURL,
                        jsSourceID: jsSourceID, jsSourceKey: jsSourceKey,
                        jsMusicInfo: jsMusicInfo, translatedLyrics: translatedLyrics)
        }
        var copy = self
        if let coverURL { copy.coverURL = coverURL }
        return copy
    }
}

// MARK: - 播放历史分组

enum HistoryGroup: String, CaseIterable, Identifiable {
    case today, yesterday, earlier

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today:     return "今天"
        case .yesterday: return "昨天"
        case .earlier:   return "更早"
        }
    }
}

// MARK: - 歌单 / 榜单

struct Playlist: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let colors: [Color]
    let symbol: String
    let playCount: Int
    let intro: String
    let songIDs: [String]

    /// 真正参与播放的歌曲（顺序即歌单顺序）
    var songs: [Song] {
        songIDs.compactMap { id in MockData.songs.first(where: { $0.id == id }) }
    }

    static func == (lhs: Playlist, rhs: Playlist) -> Bool { lhs.id == rhs.id }
}

// MARK: - 歌手

struct ArtistProfile: Identifiable, Equatable {
    let id: String          // 用歌手名当 ID
    let name: String
    let fans: Int
    let bio: String
    let colors: [Color]
    let symbol: String
    let songs: [Song]
    let albums: [Playlist]

    static func == (lhs: ArtistProfile, rhs: ArtistProfile) -> Bool { lhs.id == rhs.id }
}

struct RankItem: Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let heat: Int
    let trend: Int   // 正数上升、负数下降、0 持平
}

// MARK: - 假数据

enum MockData {

    /// 把「行时间 + 整行文本」展开成带逐字时间戳的歌词
    ///
    /// 现在是按行时长把一个字一个字摊开（唱 K 的节奏感够了）；
    /// 换成真 LRC 时，改 lyric(_:) 的来源即可 —— 上层只认 words.time。
    private static func lyric(_ pairs: [(Double, String)]) -> [LyricLine] {
        pairs.enumerated().map { index, pair in
            let start = pair.0
            let end = index + 1 < pairs.count ? pairs[index + 1].0 : start + 6
            return LyricLine(
                time: start,
                text: pair.1,
                words: LyricsParser.distribute(pair.1, from: start, span: end - start)
            )
        }
    }

    // MARK: - 真 LRC 样例
    //
    // 第一首用增强格式（<mm:ss.xx> 逐字），第二首是普通行级 + 一行多标签。
    // 想换成自己下载的 .lrc 文件：LyricsParser.parse(try String(contentsOf: url))

    private static let sodaLRC = """
    [ti:夏日汽水]
    [ar:林屿]
    [al:气泡星球]
    [offset:0]
    [00:00.00]夏日汽水 · 林屿
    [00:06.00]<00:06.00>把<00:06.45>汽<00:06.90>水<00:07.35>摇<00:07.80>成<00:08.25>一<00:08.70>场<00:09.15>小<00:09.60>雨
    [00:12.00]<00:12.00>气<00:12.42>泡<00:12.84>在<00:13.26>掌<00:13.68>心<00:14.10>偷<00:14.52>偷<00:14.94>呼<00:15.36>吸
    [00:18.00]<00:18.00>你<00:18.40>笑<00:18.80>起<00:19.20>来<00:19.60>像<00:20.00>柠<00:20.40>檬<00:20.80>的<00:21.20>酸
    [00:24.00]<00:24.00>我<00:24.50>又<00:25.00>一<00:25.50>次<00:26.00>忘<00:26.50>了<00:27.00>长<00:27.50>大
    [00:31.00]整个夏天都在跌跌撞撞
    [00:38.00]撞进你眼睛的偏光
    [00:45.00]然后我们慢慢慢慢地
    [00:52.00]把时间都喝光
    [01:00.00]如果这是一个梦
    [01:07.00]我愿整夜不醒
    [01:14.00]听冰块在杯子里打转的声音
    [01:22.00]像你说 别走太远
    [01:30.00]整个夏天都在跌跌撞撞
    [01:38.00]撞进你眼睛的偏光
    [01:46.00]（气泡声 渐弱）
    """

    private static let metroLRC = """
    [ti:凌晨四点的地铁]
    [ar:午夜电台]
    [al:夜行生物]
    [offset:0]
    [00:00.00]凌晨四点的地铁 · 午夜电台
    [00:08.00]最后一班车开走了
    [00:15.00]站台的灯还亮着
    [00:23.00]我数着地板上的缝隙
    [00:31.00]像数我犯过的错
    [00:40.00][01:16.00]你说城市不会睡
    [00:48.00]它只是换了一张脸
    [00:57.00]在四点的地铁里
    [01:06.00]我和自己的影子失联
    [01:26.00]别叫醒我 别叫醒我
    [01:36.00]这个梦刚刚开始
    [01:46.00]隧道尽头有一点光
    [01:56.00]它不一定是出口
    """

    private static let sodaLyrics = LyricsParser.parse(sodaLRC)
    private static let metroLyrics = LyricsParser.parse(metroLRC)

    static let songs: [Song] = [
        Song(
            id: "s1",
            title: "夏日汽水",
            artist: "林屿",
            album: "气泡星球",
            duration: 213,
            cover: [Color(hex: 0x3BE87B), Color(hex: 0x1FC9C9)],
            symbol: "sparkles",
            tags: ["流行", "治愈"],
            likeBase: 128_400,
            commentBase: 3_241,
            shareBase: 8_900,
            lyrics: sodaLyrics
        ),
        Song(
            id: "s2",
            title: "凌晨四点的地铁",
            artist: "午夜电台",
            album: "夜行生物",
            duration: 245,
            cover: [Color(hex: 0x7B5CFF), Color(hex: 0xFF5CA8)],
            symbol: "moon.stars.fill",
            tags: ["独立", "氛围"],
            likeBase: 89_200,
            commentBase: 1_873,
            shareBase: 4_120,
            lyrics: metroLyrics
        ),
        Song(
            id: "s3",
            title: "海边的信号",
            artist: "潮汐乐队",
            album: "退潮之后",
            duration: 198,
            cover: [Color(hex: 0x00C2FF), Color(hex: 0x0057FF)],
            symbol: "wave.3.right",
            tags: ["民谣", "海边"],
            likeBase: 56_700,
            commentBase: 921,
            shareBase: 2_340,
            lyrics: lyric([
                (0, "海边的信号 · 潮汐乐队"),
                (7, "信号只有一格"),
                (14, "刚好够说一句想你"),
                (22, "风把沙子吹进眼睛"),
                (30, "我假装是它惹的"),
                (38, "潮水把脚印抹平"),
                (46, "像我们谁都没来过"),
                (55, "只剩一格信号"),
                (63, "和一杯放凉的咖啡")
            ])
        ),
        Song(
            id: "s4",
            title: "霓虹慢跑",
            artist: "Kira",
            album: "Neon Jog",
            duration: 231,
            cover: [Color(hex: 0xFF8A00), Color(hex: 0xFF2D55)],
            symbol: "figure.run",
            tags: ["电子", "运动"],
            likeBase: 203_900,
            commentBase: 5_602,
            shareBase: 12_800,
            lyrics: lyric([
                (0, "霓虹慢跑 · Kira"),
                (6, "沿着霓虹的边缘跑"),
                (13, "心跳踩在鼓点上"),
                (20, "城市给我一条跑道"),
                (28, "我把昨天甩在身后"),
                (36, "再快一点 再快一点"),
                (44, "直到听见自己的呼吸"),
                (53, "霓虹在背后碎成光点"),
                (62, "而我还不想停")
            ])
        ),
        Song(
            id: "s5",
            title: "旧留声机",
            artist: "顾青",
            album: "灰尘里的歌",
            duration: 267,
            cover: [Color(hex: 0xC9A227), Color(hex: 0x6B4E1F)],
            symbol: "music.note.house",
            tags: ["爵士", "复古"],
            likeBase: 34_100,
            commentBase: 704,
            shareBase: 1_960,
            lyrics: lyric([
                (0, "旧留声机 · 顾青"),
                (9, "唱针落下的一瞬间"),
                (17, "灰尘开始跳舞"),
                (26, "这张唱片我放了十年"),
                (35, "还是那一句再见"),
                (45, "旧留声机还在转"),
                (54, "转着我的整个青春"),
                (64, "别停 别停"),
                (73, "让它多唱一会儿")
            ])
        ),
        Song(
            id: "s6",
            title: "把星星戴在手上",
            artist: "苏子夜",
            album: "银河私语",
            duration: 224,
            cover: [Color(hex: 0x9B8CFF), Color(hex: 0x3B2E9E)],
            symbol: "star.circle.fill",
            tags: ["抒情", "星空"],
            likeBase: 92_800,
            commentBase: 1_502,
            shareBase: 6_310,
            lyrics: lyric([
                (0, "把星星戴在手上 · 苏子夜"),
                (8, "你说星星太远了"),
                (16, "那就把它们戴在手上"),
                (24, "让每一次挥手"),
                (32, "都像在对宇宙打招呼"),
                (41, "夜太长了 夜太长了"),
                (50, "长到能装下所有想念"),
                (60, "我把星星戴在手上"),
                (69, "等你说一句 晚安")
            ])
        )
    ]

    static let playlists: [Playlist] = [
        Playlist(id: "p1", name: "通勤耳机循环", subtitle: "32 首 · 每天两小时",
                 colors: [Color(hex: 0x3BE87B), Color(hex: 0x0E7A5F)], symbol: "headphones",
                 playCount: 1_204_000,
                 intro: "地铁上、公交上、走路的那十分钟。节奏不抢耳，但一直有东西推着你往前走。",
                 songIDs: ["s1", "s4", "s3", "s6"]),
        Playlist(id: "p2", name: "深夜别哭", subtitle: "48 首 · 22:00 后播放",
                 colors: [Color(hex: 0x7B5CFF), Color(hex: 0x2E1E7A)], symbol: "moon.haze.fill",
                 playCount: 830_200,
                 intro: "情绪低的时候不要一个人憋着。歌单里都是可以哭出来的歌，哭完就好了。",
                 songIDs: ["s2", "s6", "s5", "s3"]),
        Playlist(id: "p3", name: "跑步 160 BPM", subtitle: "26 首 · 配速 5'30\"",
                 colors: [Color(hex: 0xFF8A00), Color(hex: 0xB3241E)], symbol: "bolt.heart.fill",
                 playCount: 2_910_000,
                 intro: "BPM 卡在 155–168 之间，最后一公里会推你一把。跑不动的时候切到第 3 首。",
                 songIDs: ["s4", "s1", "s6", "s2"]),
        Playlist(id: "p4", name: "一个人的雨天", subtitle: "19 首 · 有点丧别介意",
                 colors: [Color(hex: 0x00C2FF), Color(hex: 0x073B6E)], symbol: "cloud.rain.fill",
                 playCount: 455_600,
                 intro: "窗外下雨、屋里开一盏小灯的配乐。别开大音量，留一点雨声进来。",
                 songIDs: ["s3", "s2", "s5", "s1"]),
        Playlist(id: "p5", name: "黑胶里的小酒馆", subtitle: "21 首 · 爵士手冲",
                 colors: [Color(hex: 0xC9A227), Color(hex: 0x5A3E12)], symbol: "cup.and.saucer.fill",
                 playCount: 178_400,
                 intro: "唱针落下的那一下，比咖啡先到。适合配一杯手冲和一本读不进去的书。",
                 songIDs: ["s5", "s2", "s3", "s6"]),
        Playlist(id: "p6", name: "国风新声", subtitle: "37 首 · 编曲很顶",
                 colors: [Color(hex: 0xFF5CA8), Color(hex: 0x7A1046)], symbol: "flame.fill",
                 playCount: 3_408_000,
                 intro: "古筝、笛子、电子鼓，全都往里塞。不是国风古风，是国风加新东西。",
                 songIDs: ["s6", "s1", "s4", "s5"])
    ]

    // MARK: 歌手

    /// 用歌手名反查资料：单曲、同色系头像、作品列表
    static func artist(named name: String) -> ArtistProfile {
        let own = songs.filter { $0.artist == name }
        let seed = own.first ?? songs[0]
        let fans = own.reduce(0) { $0 + $1.likeBase } / 3 + 12_000
        let albums = playlists.filter { pl in
            pl.songIDs.contains(where: { id in own.contains(where: { $0.id == id }) })
        }
        return ArtistProfile(
            id: name,
            name: name,
            fans: max(1_200, fans),
            bio: "\(seed.tags.joined(separator: " / ")) 系创作人。代表作《\(seed.title)》，擅长把日常的碎片写成副歌。",
            colors: seed.cover,
            symbol: seed.symbol,
            songs: own,
            albums: Array(albums.prefix(3))
        )
    }

    static let ranks: [RankItem] = [
        RankItem(id: "r1", title: "夏日汽水", artist: "林屿", heat: 9_820_000, trend: 3),
        RankItem(id: "r2", title: "霓虹慢跑", artist: "Kira", heat: 8_110_000, trend: 1),
        RankItem(id: "r3", title: "把星星戴在手上", artist: "苏子夜", heat: 6_740_000, trend: -1),
        RankItem(id: "r4", title: "凌晨四点的地铁", artist: "午夜电台", heat: 5_920_000, trend: 2),
        RankItem(id: "r5", title: "海边的信号", artist: "潮汐乐队", heat: 4_330_000, trend: 0),
        RankItem(id: "r6", title: "旧留声机", artist: "顾青", heat: 3_180_000, trend: -2)
    ]

    static let hotSearch: [String] = [
        "夏日汽水", "凌晨四点的地铁", "跑歌单", "国风新声", "爵士手冲", "睡前白噪音", "黑胶修复"
    ]

    static let comments: [SongComment] = [
        SongComment(user: "冰美式不加冰", text: "这首歌像夏天的第一口汽水，气儿太足了。", likes: 1_284, timeAgo: "3 分钟前", avatarHue: Color(hex: 0x3BE87B)),
        SongComment(user: "地铁十五号线", text: "循环到第 47 遍了，副歌一起还是有画面。", likes: 892, timeAgo: "12 分钟前", avatarHue: Color(hex: 0x7B5CFF)),
        SongComment(user: "阿岛", text: "前奏 0:06 那个气泡音是谁加的，天才。", likes: 604, timeAgo: "1 小时前", avatarHue: Color(hex: 0xFF8A00)),
        SongComment(user: "晚风有点凉", text: "在重庆的轻轨上听的，窗外全是江。", likes: 311, timeAgo: "2 小时前", avatarHue: Color(hex: 0x00C2FF)),
        SongComment(user: "不想上班的鲸", text: "已经加进通勤歌单了，感谢推荐。", likes: 207, timeAgo: "5 小时前", avatarHue: Color(hex: 0xFF5CA8)),
        SongComment(user: "旧唱片店", text: "编曲的贝斯线真的顶，建议戴耳机。", likes: 168, timeAgo: "昨天", avatarHue: Color(hex: 0xC9A227)),
        SongComment(user: "Lin.", text: "每次难过就来听这个，会好一点。", likes: 95, timeAgo: "昨天", avatarHue: Color(hex: 0x9B8CFF)),
        SongComment(user: "十二月的猫", text: "求个现场版！！", likes: 61, timeAgo: "2 天前", avatarHue: Color(hex: 0xFF4D6D))
    ]

    // MARK: 评论池（翻页 + 回复 用）

    static let commentUsers: [String] = [
        "冰美式不加冰", "地铁十五号线", "阿岛", "晚风有点凉", "不想上班的鲸",
        "旧唱片店", "Lin.", "十二月的猫", "海边的信号塔", "周三打烊",
        "耳机里的雨", "把星星摘下来"
    ]

    static let commentTexts: [String] = [
        "这首歌像夏天的第一口汽水，气儿太足了。",
        "循环到第 47 遍了，副歌一起还是有画面。",
        "前奏 0:06 那个气泡音是谁加的，天才。",
        "在重庆的轻轨上听的，窗外全是江。",
        "已经加进通勤歌单了，感谢推荐。",
        "编曲的贝斯线真的顶，建议戴耳机。",
        "每次难过就来听这个，会好一点。",
        "求个现场版！！",
        "副歌那一下鼓点，起鸡皮疙瘩。",
        "凌晨三点，一个人，这首歌。",
        "把歌词抄在本子上了，字比歌还慢。",
        "这编曲的留白比填满更厉害。",
        "推荐给室友了，他说想听一整晚。",
        "第一次听就记住旋律了，太顺。",
        "骑车听这个差点闯红灯，别学我。",
        "适合在雨天和晴天之间听。"
    ]

    static let replyTexts: [String] = [
        "同感，副歌太顶了。",
        "已单曲循环一整晚。",
        "求歌单链接！",
        "哈哈哈我上周也是。",
        "这首歌真的被埋没了。",
        "耳朵怀孕系列。"
    ]

    /// 分页生成评论：同一页永远给同样的内容，翻页不会闪、不会重复
    static func commentPage(_ page: Int, pageSize: Int = 8) -> [SongComment] {
        let palette: [Color] = [
            Color(hex: 0x3BE87B), Color(hex: 0x7B5CFF), Color(hex: 0xFF8A00),
            Color(hex: 0x00C2FF), Color(hex: 0xFF5CA8), Color(hex: 0xC9A227),
            Color(hex: 0x9B8CFF), Color(hex: 0xFF4D6D)
        ]

        var result: [SongComment] = []
        for i in 0..<pageSize {
            let n = page * pageSize + i
            let user = commentUsers[(n * 3 + page) % commentUsers.count]
            var comment = SongComment(
                user: user,
                text: commentTexts[(n * 5 + 2) % commentTexts.count],
                likes: max(3, 2_600 / (n + 3)),
                timeAgo: timeAgoLabel(n),
                avatarHue: palette[n % palette.count]
            )

            // 每三条带一层回复，演示"回复层级"
            if n % 3 == 0 {
                comment.replies = (0..<2).map { k in
                    SongComment(
                        user: commentUsers[(n + k + 4) % commentUsers.count],
                        text: replyTexts[(n + k) % replyTexts.count],
                        likes: max(0, 40 - n * 2 - k * 5),
                        timeAgo: "刚刚",
                        avatarHue: palette[(n + k + 3) % palette.count],
                        replyTo: user
                    )
                }
            }
            result.append(comment)
        }
        return result
    }

    private static func timeAgoLabel(_ n: Int) -> String {
        if n < 8 { return "\(max(1, (n * 7 + 3) % 60)) 分钟前" }
        if n < 24 { return "\(max(1, (n * 3) % 24)) 小时前" }
        return "\(n / 8) 天前"
    }
}
