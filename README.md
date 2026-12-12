# Soda · 汽水音乐风 iOS 音乐播放器（SwiftUI）

仿 **汽水音乐** 交互与视觉的 iOS 端播放器：沉浸式竖滑切歌、全屏唱片/歌词双模、**逐字卡拉OK歌词**、评论区半屏弹层、**歌单详情页 / 歌手主页**、**锁屏线控**、MiniPlayer 悬浮条。
纯 SwiftUI + AVFoundation + MediaPlayer，**零图片素材**（封面默认代码生成渐变，也可以接真实专辑图），拉下来就能跑。

- 最低系统：iOS 17.0
- 开发环境：Xcode 15 及以上
- 无第三方依赖，不需要 CocoaPods / SPM
- 代码量：62 个 Swift 文件 / 约 17280 行（App 61 + Widget 1）

> **声明**
>
> 1. 这个仓库是 SwiftUI / AVFoundation 的练习与演示工程，**不附带任何音源脚本或插件**，
>    需要自己导入（见「在线导入 + 内置示例源」）。
> 2. UI 交互参考了汽水音乐，仅学习用途，与字节跳动及其关联公司无关；
>    「汽水音乐」是其权利人的商标，本项目不主张任何相关权利。
> 3. 所有集成的第三方音源/插件版权归各自作者，本项目只提供运行时，不对其内容负责。

想提 PR 先看 [`CONTRIBUTING.md`](CONTRIBUTING.md)：环境、涉及的三条自检命令、提交规范、别提交什么，都写在里面。

## 界面预览

> 下面是从设计稿切出来的单屏图。可交互版本见 [`preview/soda-preview.html`](preview/soda-preview.html)
> （浏览器直接打开，右上角能切 **深色 / 浅色 / 对照**）。

<table>
  <tr>
    <td align="center"><img src="preview/shot-01-dark.png" width="240"><br><sub>① 首页 · 沉浸式竖滑切歌</sub></td>
    <td align="center"><img src="preview/shot-02-dark.png" width="240"><br><sub>② 全屏播放页 · 歌词模式（点封面切唱片）</sub></td>
    <td align="center"><img src="preview/shot-03-dark.png" width="240"><br><sub>③ 发现 · 搜索 / 歌单 / 热歌榜（带 MiniPlayer）</sub></td>
    <td align="center"><img src="preview/shot-13-dark.png" width="240"><br><sub>⑬ 锁屏 · Live Activity 卡片 + 系统媒体控件</sub></td>
  </tr>
</table>

<details>
<summary><b>展开全部 15 屏（左深色 / 右浅色）</b></summary>

| 页面 | 深色 | 浅色 |
|---|---|---|
| ① 首页 · 沉浸式竖滑切歌 | <img src="preview/shot-01-dark.png" width="200"> | <img src="preview/shot-01-light.png" width="200"> |
| ② 全屏播放页 · 歌词模式（点封面切唱片） | <img src="preview/shot-02-dark.png" width="200"> | <img src="preview/shot-02-light.png" width="200"> |
| ③ 发现 · 搜索 / 歌单 / 热歌榜（带 MiniPlayer） | <img src="preview/shot-03-dark.png" width="200"> | <img src="preview/shot-03-light.png" width="200"> |
| ④ 歌单详情 · 播放全部 / 收藏 / 按时长排序 + 歌曲列表 | <img src="preview/shot-04-dark.png" width="200"> | <img src="preview/shot-04-light.png" width="200"> |
| ⑤ 歌手主页 · 关注 / 热门单曲 / 参与歌单 / 简介 | <img src="preview/shot-05-dark.png" width="200"> | <img src="preview/shot-05-light.png" width="200"> |
| ⑥ 评论弹层 · 分页加载 / 展开收起回复 / 回复 @某人 | <img src="preview/shot-06-dark.png" width="200"> | <img src="preview/shot-06-light.png" width="200"> |
| ⑦ 播放队列 · 正在播放 / 待播列表 / 长按调整 | <img src="preview/shot-07-dark.png" width="200"> | <img src="preview/shot-07-light.png" width="200"> |
| ⑧ 下载管理 · 进度 / 大小 / 失败原因 / 删除 | <img src="preview/shot-08-dark.png" width="200"> | <img src="preview/shot-08-light.png" width="200"> |
| ⑨ 播放历史 · 今天 / 昨天 / 更早 + 播放全部 | <img src="preview/shot-09-dark.png" width="200"> | <img src="preview/shot-09-light.png" width="200"> |
| ⑩ 音源管理 · 能力标签 / 调试台 / 直链缓存 | <img src="preview/shot-10-dark.png" width="200"> | <img src="preview/shot-10-light.png" width="200"> |
| ⑪ MusicFree · 插件搜索 / 长按喜欢入队 | <img src="preview/shot-11-dark.png" width="200"> | <img src="preview/shot-11-light.png" width="200"> |
| ⑫ 插件账号 · 扫码登录 / Cookie 注入 | <img src="preview/shot-12-dark.png" width="200"> | <img src="preview/shot-12-light.png" width="200"> |
| ⑬ 锁屏 · Live Activity 卡片 + 系统媒体控件 | <img src="preview/shot-13-dark.png" width="200"> | <img src="preview/shot-13-light.png" width="200"> |
| ⑭ 存储空间 · 分类占用 / 分段占比 / 逐项清理 | <img src="preview/shot-14-dark.png" width="200"> | <img src="preview/shot-14-light.png" width="200"> |
| ⑮ 搜索结果 · 本地 + 在线（MusicFree 插件） | <img src="preview/shot-15-dark.png" width="200"> | <img src="preview/shot-15-light.png" width="200"> |

</details>

**整张总览**：[深色十五屏](preview/shot-all.png) · [浅色十五屏](preview/shot-light.png) · [深浅对照长图](preview/shot-compare.png)

---

## 一、打开就跑

```
open SodaMusic/SodaMusic.xcodeproj        # macOS
```

1. 选中 `SodaMusic` target → Signing & Capabilities → Team 选你自己的（跑模拟器不用签名）。
2. 选 iPhone 15 / 16 模拟器 → ⌘R。
3. 首页自动列出 6 首歌并开始"播放"（演示时钟，走真实计时但没声音，见第五节）。

> 没有 Xcode 的话先看上面的「界面预览」，或者打开 `preview/soda-preview.html` 玩可交互版。
> 右上角有 **深色 / 浅色 / 对照** 三档：对照模式会把每一屏做成「深色 | 浅色」左右并列。
> 不想开浏览器就看 `shot-all.png`（深色十五屏）、`shot-light.png`（浅色十五屏）、`shot-compare.png`（对照全景长图）。
> 要逐屏发的话，`shot-01-dark` … `shot-15-light` 共 30 张单屏图，统一 418×886。

---

## 二、功能清单（按实现顺序）

| # | 功能 | 说明 |
|---|---|---|
| 1 | **锁屏 / 控制中心 / 线控** | `MPNowPlayingInfoCenter` 写元数据，`MPRemoteCommandCenter` 接管播放暂停、上下首、进度拖动；封面用 `ImageRenderer` 把渐变封面渲染成 UIImage |
| 2 | **逐字歌词** | 当前行用遮罩按时间比例"擦"出来，唱到哪亮到哪，带辉光 |
| 3 | **歌单详情页** | 大封面 + 介绍 + 播放全部 + 时长排序 + 歌曲列表 + 右下 MiniPlayer |
| 4 | **歌手主页** | 头像 / 粉丝 / 简介 / 热门单曲（可展开）/ 参与的歌单横滑 |
| 5 | **真实专辑图** | `Song.coverURL` 一填，`CoverArt` 自动用 `AsyncImage` 顶上，没图就退回渐变，不闪白 |
| 6 | **评论分页 + 回复层级** | `CommentStore` 每页 8 条、最多 4 页，二级回复可展开 / 收起，回复模式带 "@某人" |
| 7 | **收藏持久化** | 喜欢的歌、收藏的歌单、最近播放、播放模式全部落 `UserDefaults`，杀进程重开还在 |
| 8 | **播放队列页** | 正在播放 + 待播列表，**按住把手拖拽排序**，长按可「下一首播放 / 上移 / 下移 / 移出队列」，还能清空待播 |
| 9 | **逐字歌词（时间戳级）** | 每句拆成 token，每个 token 带自己的时间戳，唱到哪亮到哪；点某句直接跳到那句 |
| 10 | **下载真正落盘** | URLSession 拉文件 → `Documents/SodaDownloads` → `index.json` 记录；播放自动优先用本地文件 |
| 11 | **下载管理页** | 进度百分比 / 文件大小 / 失败原因 / 单条删除 / 清空；点一行就播本地文件 |
| 12 | **播放历史页** | 按 今天 / 昨天 / 更早 分组，显示「几分钟前 / 昨天 21:03」，可播放全部 / 清空 |
| 13 | **真 LRC 解析** | 行级 / 增强逐字 `<mm:ss.xx>` / 一行多标签 / `[offset:]` / 元信息，没有逐字标签的行自动按字数摊开 |
| 14 | **下载断点续传** | 暂停 → `cancel(byProducingResumeData:)` 存 resumeData；继续 → `downloadTask(withResumeData:)`；断网失败也保住进度 |
| 15 | **队列让位动画** | 待播列表换成 `List` + `.onMove/.onDelete`，「排序」进入编辑态，拖动时下面的行自动让开 |
| 16 | **浅色主题** | `Color(uiColor:)` 动态色，深色/浅色/跟随系统三档，落盘保存；首页和全屏播放页固定深色舞台 |
| 17 | **第三方 JS 音源** | JavaScriptCore 跑洛雪 LX 协议：导入 .js → 抓 `send(inited)` 能力表 → 没有直链的歌交给它解析播放地址；带**调试台** |
| 18 | **MusicFree 插件** | 另一套协议（module.exports + search/getMediaSource），自带搜索：导入 .js → 搜歌 → 直接播 |
| 19 | **后台下载队列** | 串行调度（一次一个）+ 后台 URLSession（退到后台继续下）+ 排队位次显示 |
| 20 | **收藏歌单入口** | 我的 → 收藏的歌单：列表、进详情、取消收藏 |
| 21 | **双语歌词** | 插件给的 `tlyric` 一起缓存，逐行在主歌词下方显示翻译 |
| 22 | **定时关闭 / 倍速** | 15·30·60 分钟或"播完这首"自动停；0.75x~2x 循环 |
| 23 | **歌词校准** | 每首歌一份 ±3 秒偏移，±0.1 / ±0.5 微调，落本地 |
| 24 | **按行自动对齐** | 音频能量找起音点 + DP 对齐，把每句吸到真实开口位置 |
| 25 | **账号登录** | 网易云 / QQ / 酷狗 / 汽水等插件的扫码登录与 Cookie 注入 |
| 26 | **我的歌单** | 登录后读 `getUserPlaylists`，歌单 → 歌曲两级，直接播 |
| 27 | **播放全部 / 全部下载** | 歌单一次灌进队列；批量解析后串行入下载队列 |
| 28 | **LX 协议补全** | `lyric`/`pic`/`search` action、`utils.crypto`、多源自动降级 |
| 29 | **登录过期提示** | 主动校验 + 失败时识别 auth 错误，亮横幅一键重登 |
| 30 | **队列整条可拖 / 下拉阻尼** | 队列合并成一段可任意拖（当前歌锁位）；播放页橡皮筋阻尼 |
| 31 | **手动导入 .lrc** | 文件选择器 → 解析 → 存盘，优先级高于插件歌词 |
| 32 | **灵动岛 / 锁屏** | Live Activity：锁屏卡片 + 灵动岛三态，进度条自走不推流 |
| 33 | **音效** | 5 段均衡器（MTAudioProcessingTap + 双二阶），7 个预设 |
| 34 | **存储空间管理** | 沙盒分类统计 + 分段占比条 + 逐项清理（带确认） |
| 35 | **AutoMix** | 双播放器交叉淡入淡出（3/5/8/12 秒），下一首提前预取 |
| 36 | **搜索页接在线源** | 本地搜完自动搜 MusicFree 插件，结果同屏可播 |
| 37 | **播放偏好** | 音质偏好 / 仅 Wi-Fi 下载 / 队列持久化 |
| 38 | **多平台账号管理** | 一个页面看所有平台登录态，逐个登录 / 一键全退 |
| 39 | **自建歌单** | 建歌单 / 加歌 / 拖拽排序 / 长按「加入歌单」 |
| 40 | **本地音乐导入** | 从「文件」导入音频，读元数据+封面，进搜索与歌单 |
| 41 | **收听统计** | 7 天柱状图 / 最常听歌曲歌手 / 连续天数 |
| 42 | **外接设备自动亮歌词** | 蓝牙/有线/AirPlay 接入即切歌词模式 |
| 43 | **与其他应用同时播放** | 独占 / 混音 / 压低别人三种音频会话模式 |
| 44 | **缓存上限管理** | 直链 / 歌词 / 下载三档上限，超了按 LRU 自动淘汰 |
| 45 | **在线导入 + 内置示例源** | 贴链接直接装音源/插件；内置示例源一键试用 |

外加原有的：竖滑切歌、唱片旋转、评论弹层、搜索、榜单、我的、Toast。

---

## 三、目录结构

```
SodaMusic/
├── SodaMusic.xcodeproj          # 脚本生成，见第八节
├── SodaMusic/
│   ├── SodaMusicApp.swift             # 入口 + 绑定 NowPlayingCenter
│   ├── Theme/
│   │   └── SodaTheme.swift            # 设计令牌：色板 / 字体 / 圆角 / 时间格式化
│   ├── Models/
│   │   └── SodaModels.swift           # Song / LyricLine / SongComment / Playlist / ArtistProfile + 假数据
│   ├── Shared/
│   │   └── PlaybackActivity.swift     # App / Widget 共享的活动数据契约
│   ├── Services/
│   │   ├── LyricsParser.swift         # LRC 解析（行级 / 逐字 / 多标签 / offset）
│   │   ├── JSSourceEngine.swift       # 洛雪 LX 音源（JavaScriptCore + lx 运行时）
│   │   ├── MusicFreeEngine.swift      # MusicFree 插件宿主（迷你 axios + __http 桥）
│   │   ├── WordLyricConverter.swift   # 逐字数组 → 增强 LRC
│   │   └── CryptoBridge.swift         # CommonCrypto：MD5/SHA/AES 给插件用
│   ├── Audio/
│   │   ├── AudioPlayerManager.swift   # 播放内核（AVPlayer + 演示时钟 + 队列 + 落盘）
│   │   ├── DownloadManager.swift      # 串行队列 + 后台会话 + 断点续传 + 冷启动复活
│   │   ├── LinkCache.swift            # 调试台解析出的直链，绑到某首歌上
│   │   ├── ExternalLibrary.swift      # 外部来源的歌落盘成"正式歌单里的歌"
│   │   ├── LibraryStorage.swift       # UserDefaults 快照读写
│   │   └── NowPlayingCenter.swift     # 锁屏 / 控制中心 / 线控
│   ├── Views/
│   │   ├── RootView.swift             # TabBar / MiniPlayer / 全屏播放器 / Toast
│   │   ├── Components/
│   │   │   └── SodaComponents.swift   # 封面(含真实图) / 歌单封面 / 极光背景 / 进度条 / 互动栏 / 跑马灯 / 唱片旋转
│   │   ├── Feed/
│   │   │   └── FeedScreen.swift       # 首页：竖滑整屏切歌
│   │   ├── Player/
│   │   │   ├── PlayerScreen.swift     # 全屏播放页 + 唱片 + 逐字歌词
│   │   ├── LinkInfoSheet.swift    # 直链缓存详情（重解析 / 复制 / 删除）
│   │   │   ├── CommentsSheet.swift    # 评论弹层（分页 / 回复 / 点赞）
│   │   │   ├── CommentStore.swift     # 评论分页与回复状态
│   │   │   └── QueueSheet.swift       # 播放队列页
│   │   ├── Discover/
│   │   │   ├── SearchScreen.swift     # 发现：搜索 / 歌单网格 / 榜单
│   │   │   ├── PlaylistDetailScreen.swift  # 歌单详情 + 通用 SongRow
│   │   │   └── ArtistScreen.swift     # 歌手主页
│   │   └── Profile/
│   │       ├── ProfileScreen.swift    # 我的
│   │       ├── DownloadsScreen.swift  # 下载管理
│   │       ├── HistoryScreen.swift    # 播放历史
│   │       ├── SourcesScreen.swift    # 音源管理（导入 .js / 能力标签 / 调试入口）
│   │       ├── SourceDebugView.swift  # 音源调试台（手填 musicInfo → musicUrl）
│   │       └── MusicFreeScreen.swift  # MusicFree 插件：导入 / 搜索 / 播放
│   ├── Assets.xcassets
│   └── Preview Content/
├── tools/
│   ├── gen-xcodeproj.mjs        # 重新生成 pbxproj
│   ├── probe-lx.mjs             # 探针：假 lx 运行时里跑源，看它用了哪些 API
│   ├── probe-lx-live.mjs        # 探针：真实 fetch，验证 search / musicUrl
│   └── probe-inited.mjs         # 探针：打印 send(inited) 上报的能力清单
├── examples/demo-source.js      # 可直接导入的示例源
└── preview/
    ├── soda-preview.html        # 九屏视觉稿，深色/浅色/对照三档
    ├── shot-all.png             # 深色总览 1400×4699
    ├── shot-light.png           # 浅色总览 1400×4718
    ├── shot-compare.png         # 对照全景长图 1400×13724
    └── shot-01-dark.png … shot-15-light.png
                                 # 单屏 30 张，全部 418×886，逐屏可用
```

---

## 四、四十七个后加的功能，具体怎么实现的

### 1. 锁屏 / 线控 — `Audio/NowPlayingCenter.swift`

```swift
NowPlayingCenter.shared.bind(to: player)   // App 启动时 .task 里调一次
```

- 订阅 `player.$currentSong` / `$isPlaying` / `$elapsed`（秒级去重），分别刷新元数据、播放状态、进度；
- 元数据写 `MPMediaItemPropertyTitle / Artist / AlbumTitle / PlaybackDuration / Artwork`；
- 指令：`playCommand`、`pauseCommand`、`togglePlayPauseCommand`、`nextTrackCommand`、`previousTrackCommand`、`changePlaybackPositionCommand`；
- 把 `skipForward / skipBackward / seekForward / seekBackward` 全部 `isEnabled = false`，免得控制中心冒出一堆没语义的按钮；
- 封面：`ImageRenderer(content: CoverArt(...))` → `uiImage` → `MPMediaItemArtwork`，按 `song.id` 缓存。

> 后台播放要真出声，`INFOPLIST_KEY_UIBackgroundModes = audio` 已经写在 build settings 里了。

### 2. 逐字歌词 — `PlayerScreen.swift` 的 `KaraokeLine`

不用一行行拆字打时间戳，用"擦除"更准也更好看：

```swift
ZStack(alignment: .leading) {
    Text(text).foregroundStyle(baseColor)            // 底：没唱到的
    Text(text).foregroundStyle(Soda.accent)          // 上：唱到的
        .mask(alignment: .leading) {
            Rectangle().frame(width: width * progress)
        }
}
```

`progress` 由相邻两行时间差推算：`(elapsed - 本行时间) / (下一行时间 - 本行时间)`。
播放器 `tickInterval` 顺手从 0.25s 提到 **0.1s**，擦除才够顺；进度条、自动下一首也跟着更细腻。

### 3. 歌单详情页 — `Views/Discover/PlaylistDetailScreen.swift`

`Playlist` 模型加了 `intro` 和 `songIDs`，`songs` 是计算属性（顺序即歌单顺序）：

```swift
struct Playlist {
    let intro: String
    let songIDs: [String]
    var songs: [Song] { songIDs.compactMap { id in MockData.songs.first { $0.id == id } } }
}
```

页面结构：渐变 hero（大封面 + 名字 + 播放量）→ 播放全部 / 收藏 / 下载 / 按时长排序 → 介绍 → 歌曲列表。
入口：发现页的歌单卡片点一下就是详情；底部 `safeAreaInset` 挂 MiniPlayer。

列表行抽成了 `SongRow`，歌手主页也复用它。

### 4. 歌手主页 — `Views/Discover/ArtistScreen.swift`

`MockData.artist(named:)` 用歌手名反查：单曲、同色系头像、参与过的歌单、简介（拿第一首歌的标签拼的）。

入口有两个：
- 首页右侧那个头像（连那个 ⨁ 一起点）
- 全屏播放页里歌手名（我给它加了下划线，看得出能点）

### 5. 真实专辑图 — `CoverArt`

```swift
Song(..., coverURL: URL(string: "https://cdn.example.com/cover.jpg"))
```

`CoverArt` 现在是四层：渐变底 → 光斑 → `AsyncImage` 真实图 → 符号兜底 + 描边。
图片没回来时先看渐变（不会白屏闪烁），回来了 `imageLoaded = true` 就把光斑和符号藏掉。

### 6. 评论分页 + 回复层级 — `CommentStore.swift` / `CommentsSheet.swift`

没有后端，就假装有：`MockData.commentPage(page:)` 按页生成，同一页永远给同样的内容（翻页不会闪、不会重复），每页 8 条、最多 4 页，`loadMore()` 里 `sleep 380ms` 模拟网络。

```swift
@MainActor
final class CommentStore: ObservableObject {
    @Published private(set) var comments: [SongComment] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasMore = true
    @Published private(set) var total = 0
    func loadMore() async { ... }              // 翻页
    func toggleLike(_ id: UUID)                // 一级/二级都能点赞
    func toggleReplies(_ id: UUID)             // 展开 / 收起
    func post(_ text: String, replyingTo:)     // 发评论 or 回复
}
```

- 列表底部有「加载更多评论」+ 加载中转圈 + 「— 到底了 —」三段式；
- 每三条评论自带两层回复，默认收起，点「展开 2 条回复」才出来；
- 点任意一条的「回复」，输入框上方冒出一条 `回复 @某人 …` 的提示条（可取消），发出去会插进对应楼层并自动展开；
- 真接接口时只把 `sleep` 换成 URLSession，UI 一行不动。

### 7. 收藏持久化 — `LibraryStorage.swift`

用 `UserDefaults` 存一份 JSON 快照，体量小、不用迁移、删 App 才清：

```swift
struct LibrarySnapshot: Codable {
    var liked: [String]            // 喜欢的歌 id
    var collected: [String]        // 收藏的单曲
    var collectedPlaylists: [String]
    var recent: [String]           // 最近播放（最多 30，新的在前）
    var repeatMode: String
}
```

`AudioPlayerManager` 在 `init` 里 `restoreLibrary()`，每次点赞 / 收藏 / 切歌 / 改播放模式都 `persist()`。
为了不在恢复时反向写盘，恢复期间用 `suppressPersist` 顶住。

效果：
- 首页点心 → 杀掉 App → 重开还是红的；
- 「我的」里的「喜欢」数字、「最近播放」列表都跟着变；
- 「设置 → 清除本地收藏」一键重置。

### 8. 播放队列页 — `QueueSheet.swift`

`queue` 从 `private` 提到 `@Published private(set) var queue: [Song]`，于是：

```swift
player.upNext            // 当前歌之后的待播
player.playAtQueueIndex(i)
player.playNext(song)    // 插到当前歌后面
player.moveInQueue(id:by: -1)   // 上移 / 下移
player.removeFromQueue(id:)     // 移除（正好是当前歌就顺势播下一首）
player.clearUpNext()            // 清空待播，保留当前
```

入口在全屏播放页的胶囊按钮「队列 N」。弹层里分「正在播放」和「接下来播放」，长按任意一行出菜单：
下一首播放 / 上移 / 下移 / 从队列移除。头部还能直接切播放模式、清空待播。

### 9. 逐字歌词（时间戳级）— `SodaModels.swift` / `PlayerScreen.swift`

模型里每句歌词多了一份 `words`，每个 token 自带时间戳：

```swift
struct LyricWord { let text: String; let time: TimeInterval }
struct LyricLine { let time: TimeInterval; let text: String; var words: [LyricWord] = [] }
```

Mock 数据用 `splitWords()` 生成：中文按字切、英文按词切，按 token 数均分这一句的时长（留 12% 给句尾换气）。
接真 LRC 的增强格式（`<00:12.34>` 那种逐字标签）时，只要换掉数据来源，UI 层一行不用改。

渲染只对**当前行**做 token 化（省得几百个小视图每帧重排）：

```swift
FlowLayout(spacing: 0, lineSpacing: 7) {
    ForEach(line.words) { word in
        ZStack(alignment: .leading) {
            Text(word.text).foregroundStyle(.white.opacity(0.30))          // 没唱到
            Text(word.text).foregroundStyle(Soda.accent)                    // 唱到了
                .mask(alignment: .leading) { Rectangle().frame(width: w * p) }
        }
    }
}
```

`p = (elapsed - word.time) / (下一个 token.time - word.time)`，所以是"顺着句子一个字一个字亮"，
而不是整行一起变色。其他行直接用一段 `Text`（唱完的是主题色、没唱的是灰色）。

顺手加了个交互：**点任意一句歌词 → 跳到那句**（`onSeek` 闭包 → `player.seek(toFraction:)`）。

### 10. 下载真正落盘 — `DownloadManager.swift`

不是假进度条，是真下载：

```swift
let task = URLSession.shared.downloadTask(with: url) { tempURL, response, error in ... }
// URLSessionTask.progress 是 KVO 兼容的，比写 delegate 省事
observers[id] = task.progress.observe(\.fractionCompleted, options: [.new]) { ... }
```

- 存到 `Documents/SodaDownloads/<songID>.<ext>`，扩展名从 `suggestedFilename` 取，取不到给 `.mp3`；
- 同目录写一份 `index.json`（标题、歌手、文件名、字节数、时间），启动时读回来并**校验文件还在**，被系统清了就自动剔除；
- 播放时 `AudioPlayerManager.load()` 会先问 `DownloadManager.localURL(for:)`，有本地文件就放本地（省流量、断网能放）；
- 没填 `song.audioURL` 的歌返回 `.noSource`，明确提示"这首没有音源"，**不假装下载成功**。

想真跑一遍，随便给某首歌填个音频地址就行：

```swift
Song(..., audioURL: URL(string: "https://your-cdn.com/summer-soda.m4a"))
```

### 11. 下载管理页 — `DownloadsScreen.swift`

从「我的 → 下载管理」进。头部是「已下载 N 首 · 共 X MB」；每行显示封面、歌名、歌手 + 状态：

- 下载中 → 绿色百分比 + 一条细进度条；
- 已完成 → 文件大小（`ByteCountFormatter`）；
- 失败 → 红色原因（超时 / 写入失败）。

点一行直接播本地文件，右侧垃圾桶单条删，右上角垃圾桶清空（带二次确认）。

### 12. 播放历史页 — `HistoryScreen.swift`

以前只存 id，现在 `LibrarySnapshot` 多了一列 `recentAt: [String: Double]`（id → 上次播放的 unix 时间），
并且**手写了 `init(from:)`**，老版本数据缺这个字段也不会解码失败。

页面按 `今天 / 昨天 / 更早` 分组，每行右侧显示 `刚刚 / 12 分钟前 / 昨天 21:03 / 4 月 8 日`，
顶部有「播放全部」，右上角可清空（只清历史，不动收藏）。

### 13. 真 LRC 解析 — `Services/LyricsParser.swift`

不是"看起来像 LRC"，是真按格式解：

```
[ti:夏日汽水]                                   ← 元信息（ti/ar/al/by/offset）
[offset:-500]                                  ← 整体前后偏移（毫秒）
[00:12.00]把汽水摇成一场小雨                     ← 普通行级
[00:40.00][01:16.00]你说城市不会睡               ← 一行挂多个时间标签
[00:06.00]<00:06.00>把<00:06.45>汽<00:06.90>水  ← 增强逐字（A2 扩展）
```

```swift
let lyrics = LyricsParser.parse(try String(contentsOf: url, encoding: .utf8))
```

- 解析时先扫元信息、再连续吃 `[mm:ss.xx]` 标签，剩下的才是正文；
- 正文里有 `<mm:ss.xx>` 就按标签切 token，没有就 `distribute()` 按字数把这一句的时长摊开（留 12% 换气）；
- 一行多标签会复制成多条歌词（各自偏移），最后整体按时间排序。

工程里两首示例歌走的就是这条路：夏日汽水用增强逐字格式，凌晨四点的地铁用普通格式 + 多标签。
换自己的 `.lrc` 文件只要一行 `LyricsParser.parse(...)`，模型层不用动。

### 14. 下载断点续传 — `DownloadManager.swift`

```swift
pause(_ id:)        // task.cancel(byProducingResumeData:) → resume/<id>.dat
resume(_ song:)     // session.downloadTask(withResumeData:)
hasResumeData(_:)   // 有没有半截文件
```

- `start()` 会自动判断：已下载 → `.alreadyDownloaded`，在跑 → `.downloading`，有 resumeData → 直接接着下；
- 网络断了但系统给了 `NSURLSessionDownloadTaskResumeData`，也会存下来并把状态标成 `.paused`，而不是判死刑；
- 进度条继续显示「已暂停 42%（可续传）」，行内按钮变成 ↻ 继续；
- 删除 / 清空会连 `resume/` 里的半截数据一起清掉。

### 15. 队列让位动画 — `QueueSheet.swift`

待播列表从 `ScrollView` 换成 `List`，只为了让系统原生的「拖动时下面的行让开」的动画：

```swift
ForEach(upNext) { song in row(song) }
    .onMove { source, dest in player.moveUpNext(from: source, to: dest) }
    .onDelete { offsets in offsets.map { upNext[$0].id }.forEach { player.removeFromQueue(id: $0) } }
```

- 头部有「排序 / 完成」开关，切换 `EditMode`；进入编辑态右侧出现拖拽把手、左侧出现删除圆点；
- `moveUpNext(from:to:)` 只动「当前歌之后」那一段，当前歌本身 `moveDisabled(true)` 锁死；
- 列表背景 `scrollContentBackground(.hidden)`，行背景清空，保持深色弹层的观感。

### 16. 浅色主题 — `SodaTheme.swift`

用 `Color(uiColor: UIColor { trait in ... })` 做动态色，主题切换只改一处：

```swift
static let bg = Color.adaptive(dark: 0x08080A, light: 0xF4F5F7)
static let textPrimary = Color.adaptive(dark: 0xFFFFFF, light: 0x0B0C10)
static func ink(_ alpha: Double) -> Color   // 深色白 / 浅色近黑，带透明度
```

- 三档：深色 / 浅色 / 跟随系统，存在 `LibrarySnapshot.appearance` 里，重启还记得；
- 入口在「我的 → 外观」，点一下循环切换；
- `RootView` 上挂 `preferredColorScheme(player.appearance.colorScheme)`，UIKit 动态色自动跟着解析。

**刻意保留深色的部分**：首页沉浸流和全屏播放页（`Soda.stageDark`）——封面、歌词、极光都要那个对比度，
浅色下也只是把「外壳页面」翻白。压在渐变/封面上的文字统一用 `Soda.onArt`（永远是白）。

### 17. 第三方 JS 音源 — `Services/JSSourceEngine.swift`

用 **JavaScriptCore** 在 App 里起一个洛雪 LX 的运行时，导入 `.js` 自定义源后，没有直链的歌就交给它解析。

**导入**：「我的 → 音源管理 → 导入 js 文件」，走系统文件选择器（`.fileImporter`），
文件复制到 `Documents/SodaSources/<uuid>.js`，元信息写进同目录 `index.json`。
脚本头部的注释会被解析成名称/作者/版本：

```js
/*!
 * @name 示例音源（本地测试）
 * @version 1.0.0
 * @author SodaMusic
 */
```

**运行时**：每个源一个独立的 `JSContext`（避免全局变量互相污染），注入 `globalThis.lx`：

| 注入项 | 说明 |
|---|---|
| `lx.EVENT_NAMES` | `request` / `inited` / `updateAlert` / `downloadInfo` |
| `lx.on(name, fn)` | 脚本用它注册 `request` 处理器 |
| `lx.send(name, data)` | 目前只打印日志 |
| `lx.request(url, opts, cb)` | 桥到 `URLSession`，回 `{ statusCode, body }` |
| `lx.utils.buffer` | `from` / `bufToString`，Base64 实现 |
| `lx.registerMusicSource({...})` | 兼容老版本协议的元信息 |

**解析**：播放器 `load()` 的优先级是
`本地下载 > Song.audioURL > JS 音源 > 演示时钟`，走音源时：

```swift
func resolveMusicURL(song: Song, quality: String = "320k") async throws -> URL
// 内部：handler({ source, action: 'musicUrl', info: { musicInfo, type } })
//      → Promise.resolve 结果 → 取字符串当 URL
```

`musicInfo` 默认用 `{ name, singer, songmid }` 拼；要给真源喂完整数据，
就在 `Song` 上填 `jsSourceKey`（kw/tx/wy…）和 `jsMusicInfo`（整条搜索结果的 JSON），会原样透传。

**保护**：回调只允许 resume 一次（`OnceFlag`），20 秒没回就当超时失败，不会把 App 挂死。

**示例源**：仓库里带了 `examples/demo-source.js`，实现完整协议并返回占位直链，
导入后点「测试」能看到解析成功/失败的完整链路。

> 已知限制：只接 `musicUrl` 这一个 action（歌词/封面还没接）、`utils.crypto` 未实现（需要 md5/AES 的源会报错）、
> 不支持多源聚合并发。这几条都在第九节的待办里。

### 18. 音源调试台 / 能力清单 / 响应 headers（对真实源的适配）

拿一个真实的 `fish_music`（639KB、混淆过、声明支持 kw/wy/kg/tx/mg）实测后补的三件事：

**① 能力清单**：脚本初始化时会 `lx.send('inited', { sources: {...} })`，我们把它抓下来存进 `JSSource.capabilities`：

```swift
struct SourceCapability { var id: String; var name: String; var actions: [String]; var qualities: [String] }
```

卡片上直接显示「酷我 128k/320k · 网易 …」，一眼看出这个源支不支持搜歌、有哪些码率。
实测那个源上报的是 5 个平台、`actions: ["musicUrl"]`、码率 128k/320k/flac（部分 flac24bit）。

**② 调试台**（`SourceDebugView`）：音源管理页上的「调试台」按钮打开，可以

- 选音源 → 选平台 → 选码率；
- 手填 `musicInfo` JSON（或点「填入当前歌曲」）；
- 点「解析」直接调 `musicUrl`，成功显示直链（可复制、**可一键试听**），失败给出音源抛的原始错误。

试听走 `AudioPlayerManager.audition(url:title:)`：临时造一首「第三方音源 · 调试台」的占位歌，
`startPlayer(url:)` 拉起 AVPlayer 并弹出全屏播放页（不进播放历史）。

解析成功后还能点「**存为《歌名》的直链**」：URL 写进 `LinkCache`（UserDefaults），
之后这首歌在列表里点开就直接播这条链，不用再过一遍 JS 音源。播放优先级变成：

```
本地下载  >  LinkCache 直链  >  Song.audioURL  >  JS 音源解析  >  演示时钟
```

> 平台直链有时效（几小时到几天），过期了在调试台重新解析一次就覆盖了。

**过期自动回退**：`startPlayer` 对 `AVPlayerItem.status` 加 KVO，一旦 `.failed`：

1. 判断是不是当前这条 item（切歌了就放弃，避免旧任务顶掉新歌）；
2. 每首歌每次加载只回退一次（`attemptedFallbackForSong`），防死循环；
3. 有缓存直链就先删掉，然后重新走一次 JS 解析；
4. 解析成功 → 自动写回 `LinkCache` 并接着播（`resume()`）；
5. 解析失败 / 回退后的链也挂 → 明确 toast「回退失败 / 音源返回的直链也放不了」，落到演示时钟。

试听用的临时歌（`audition-` 前缀）不走回退，直接提示「这条试听直链放不了」。

**缓存可见化**：靠缓存直链在放的歌，播放页歌手名后面会多一颗绿色小链徽标（`🔗 3 分钟前`），
歌单/歌手页的行标题后面也会有个小链图标。点播放页那颗徽标打开 `LinkInfoSheet`：

- 显示完整 URL、域名、缓存时间；
- **重新解析**：清缓存 → 走一次 JS 音源 → 写回并直接换到新链（`refreshLink(for:)`）；
- **复制** / **删除缓存**（下次播放会自动重新解析）。

因为这类源**只做解析、不做搜索**，没有真实 `songmid` 根本拿不到链接，这个台子就是验证链路唯一的口子。

**③ 响应 headers**：`lx.request` 的响应以前只回 `{ statusCode, body }`，现在补了 `headers`
（`HTTPURLResponse.allHeaderFields`），有些上游要读 `set-cookie` 再手动回传。

**探针工具**（`tools/probe-*.mjs`）：把某个 `.js` 丢进去就能知道它要哪些 API、支持哪些 action、有没有碰 crypto，
不用装 App 就能判断“这个源我们的运行时能不能跑”。

> 实测结论：这个 `fish_music` 只用 `EVENT_NAMES / on / send / request / env / version`，
> **`utils.crypto` 一次没碰**，所以 crypto 暂时不做。

### 19. MusicFree 插件 — `Services/MusicFreeEngine.swift`

和洛雪 LX 是**两套协议**。实测（`tools/probe-mf.mjs`）结论：

| | 洛雪 LX | MusicFree |
|---|---|---|
| 结构 | `globalThis.lx` 事件 | `module.exports` 模块 |
| 方法 | 一个 `request` 回调 | `search` / `getMediaSource` / `getLyric` / 榜单… |
| 搜索 | ❌ | ✅ 自带 |
| 外部依赖 | 无 | `require('axios')` |

所以这里的关键是**给插件造一个 axios**：迷你 axios 用约 90 行 JS 实现
（`get/post/put/request/create/interceptors/all/spread/isAxiosError`），
底层调用 Swift 注入的 `__http(configJSON, resolve, reject)` → `URLSession`。

```js
require('axios')  →  globalThis.__axios
__http(cfg, ok, err)  →  真网络；响应 { status, data(能解析就解析成对象), headers }
```

加载流程：执行脚本 → 读 `module.exports` → 方法既支持平铺（新格式）也支持 `exports.methods`（老格式）→
调用统一走 `__mfDispatch(method, argsJSON, callback)`（和 LX 一样回调转 async，25 秒超时）。

UI 在「我的 → MusicFree 插件」：导入 `.js` → 插件胶囊选择 → 搜关键词 → 结果列表（封面走 AsyncImage）→
点一行 `getMediaSource` 拿直链（**带 headers**，`AVURLAssetHTTPHeaderFieldsKey` 透传给 AVPlayer）→ 直接播。

> 局限：不是所有插件都只依赖 axios（B站/YouTube/汽水那类可能要 crypto-js、cheerio），
> 需要先用探针确认；导入 800KB~1MB 的混淆脚本目前是在主线程执行，会有 1 秒左右的卡顿。

**搜索结果进正式歌单** — `Audio/ExternalLibrary.swift`：

搜索结果是临时 Song 的话，"喜欢了但收藏里找不到、历史里重播不了"是个真问题。现在点播放/喜欢/入队时会：

1. 把元信息（标题/歌手/专辑/时长/封面配色/封面图 URL/平台）**落盘**到 `Documents/external-songs.json`；
2. 同时存下 **插件 id + 原始 musicItem JSON**，重播时可以直接问插件要新直链；
3. `AudioPlayerManager.allSongs` = 内置 6 首 + 外部库，于是
   `likedSongs` / `recentSongs` / 播放队列都能反查到它们。

搜索结果长按可以「喜欢 / 加入播放队列」，点一下直接播并进播放历史。
外部歌重播走 `resolveWithMusicFree`：拿存下来的 rawMusicItem 再问一次插件，
不会误用洛雪音源那套解析。

**外部歌歌词**：`ExternalSongRecord.lyricsLRC` 存 LRC 原文，`rebuild()` 时直接
`LyricsParser.parse()` 进 `Song.lyrics`，所以逐字高亮那套完全复用。首次播放如果没缓存，
播放器会异步调插件的 `getLyric` → 拿到 LRC → 写回 `ExternalLibrary` → 替换 `currentSong`
（不重新 load、不打断播放）。没有 `getLyric` 的插件就静默跳过。


**① 逐字歌词（`getWordByWordLyric`）**

有些插件不给普通 LRC，只给逐字数组。`WordLyricConverter.enhancedLRC(from:)` 把它转成增强 LRC：

```
[00:12.00]<00:12.00>把<00:12.45>汽<00:12.90>水…
```

- 时间单位自动识别（最大值 >1000 当毫秒处理）；
- 断行规则：间隔 >0.8s、本行满 16 字、或原始文本带换行；
- 生成的 LRC 直接进 `LyricsParser`，所以**下游一个字都不用改**，逐字高亮照常。

播放时先要 `getLyric`，没有（或实现为空）再退到 `getWordByWordLyric`。

**② 给插件补 crypto-js / qs**

密码学放 Swift 做，JS 只做 API 垫片：

| 层 | 实现 |
|---|---|
| Swift `CryptoBridge` | CommonCrypto：MD5 / SHA1 / SHA256 / AES（CBC、ECB，PKCS7 可选） |
| JS `crypto-js` | `enc.Utf8/Hex/Base64`、`mode.CBC/ECB`、`pad.Pkcs7/NoPadding`、`AES.encrypt/decrypt`、`MD5/SHA1/SHA256` |
| JS `qs` | `stringify` / `parse` |

`require('crypto-js')` / `require('qs')` / `require('axios')` 现在都能解析。
**没做**：RSA、`cheerio`、`big-integer` —— 需要这些的插件仍会报 `MODULE_NOT_FOUND`。

**③ 插件执行不卡主线程**

导入时不再在主线程跑那 800KB 混淆脚本，而是：

```
读文件落盘（主线程，快）
  → DispatchQueue.global 里建一个"只读探测"上下文（禁网、不保留）
      → 只取 name / platform / version / searchTypes
  → 回主线程写索引
```

UI 上加了「正在加载插件…」遮罩。真正的 runtime 仍然懒加载（首次搜索时建），
但那一步有搜索转圈挡着。


### 20. 后台下载队列 + 收藏歌单入口（+ 冷启动复活）

**下载改成串行 + 后台**（`Audio/DownloadManager.swift`）：

```swift
URLSessionConfiguration.background(withIdentifier: "com.soda.music.downloads")
```

- `pendingQueue` + `activeID`：一次只下一个，其余 `.queued`（UI 显示「排队中 · 第 2 位」）；
- 下完 / 失败 / 暂停都会 `pump()` 自动接下一个；
- 后台 session：App 退到后台继续下（`isDiscretionary = false` 保证不挑 Wi-Fi 时机）；
- `task.taskDescription = song.id`，为将来冷启动复活任务留了钩子；
- 排队中的行也能「取消」（直接从队列里摘掉）。

下载页概览变成：`已下载 5 首 · 共 19.8 MB · 1 个进行中 · 2 个排队 · 1 个暂停`。

**收藏的歌单**（`Views/Profile/CollectedPlaylistsScreen.swift`）：

「我的 → 收藏的歌单」，列出 `player.collectedPlaylists`，每行是歌单封面 + 名字 + 副标题 + 播放量，
点行进 `PlaylistDetailScreen`，右侧心形一键取消收藏。


### 21. 冷启动复活下载任务

后台会话被系统杀掉后重新拉起，是**靠 delegate 送事件**的；`completionHandler` 形式的任务接不住。
所以 `DownloadManager` 这一版换成了完整的 delegate 形态：

```swift
URLSession(configuration: .background(withIdentifier: "com.soda.music.downloads"),
           delegate: DownloadSessionDelegate(folder:), delegateQueue: nil)
```

**冷启动链路**

1. `AppDelegate.handleEventsForBackgroundURLSession` → 把系统的 `completionHandler` 交给 manager；
2. `init` 里用**同一个 identifier** 重建会话，delegate 立刻绑定；
3. `session.getAllTasks { }` 对账：
   - 任务还在跑 → 保持 `.running`，进度按 `task.progress` 补上；
   - 任务没了（进程被杀那会儿断的）→ 退回 `.queued`，用落盘的 `sourceURL` 重新排队；
4. `urlSessionDidFinishEvents` 里把 `completionHandler` 调掉，系统才认这一轮后台事件处理完。

**为此改了三件事**

| 改动 | 原因 |
|---|---|
| `completionHandler` 任务 → delegate 任务 | 冷启动只有 delegate 能收到事件 |
| 进度从 KVO 改成 `didWriteData` | 代理里直接给，省掉一层观察者 |
| index 从"只存已完成"改成**全量落盘** | 否则重启后不知道还有哪些在排队 |

文件落地仍在 `didFinishDownloadingTo` 里同步做（那个临时文件方法返回就没了），
之后才跳主线程更新状态，所以进程被杀也不会丢已下完的字节。

`DownloadItem` 里也补了 `sourceURL`，就是给"重启后重新入队"用的。


### 22. 双语歌词 + 定时关闭 + 倍速

**双语歌词**：`getLyric` 返回的 `tlyric` 不再丢掉。

- `MFLyric { main, translation }`，`MusicFreeEngine.parseLyricResult` 兼容
  `rawLrc / lyric / lyric.lrc / tlyric / tlrc` 这几种写法；
- 翻译 LRC 进 `ExternalSongRecord.translatedLRC`，`rebuild()` 时解析进 `Song.translatedLyrics`；
- 歌词面板按**时间就近**配对（两条 LRC 的时间戳不会完全相等）：

```swift
let matched = song.translatedLyrics.min { abs($0.time - line.time) < abs($1.time - line.time) }
guard abs(matched.time - line.time) <= 0.4 else { return nil }
```

- 命中就在主歌词下面加一行小字，当前行更亮（0.66），过去行更暗（0.22）。

**定时关闭**：`setSleepTimer(minutes:)` / `sleepUntilEndOfTrack()`

- 一个独立的 1 秒 Timer 倒数，到点 `pause()`；
- 「播完这首」用 `stopAfterCurrent` 标记，在 `handleFinish()` 里拦一下（两条播放路径都会经过它：
  演示时钟和 `addPeriodicTimeObserver`）；
- 胶囊上实时显示 `14:52`，「播完停」显示文字，激活时胶囊变绿。

**倍速**：`cyclePlaybackRate()` 按 1.0 → 1.25 → 1.5 → 2.0 → 0.75 循环。

- 关键点：`AVPlayer.play()` 会把 rate 重置成 1.0，所以 `resume()` 里 play 之后要再赋一次
  `avPlayer?.rate = Float(playbackRate)`；
- 胶囊上 1.0 时显示「倍速」（提示可点），其他值显示 `1.25x`。


### 23. 歌词手动校准

第三方音源的时间轴经常差半拍，所以每首歌可以单独调。

**存哪**：`LyricOffsetStore`（UserDefaults `soda.lyricOffset.v1`），`[songID: 秒]`，
正数 = 歌词提前（判定当前句时用 `elapsed + offset`），最大 ±3 秒，步进 0.1。

**怎么用**：播放页胶囊行多一颗「校准」（有偏移时显示 `+0.5s` 并变绿）→ 弹出面板：

```
        +0.5
          秒
[-0.5] [-0.1] [+0.1] [+0.5]
        重置为 0
```

点一下立刻生效——面板不关，歌词在背后同步移动，方便边听边对。

**渲染侧**：`LyricsPanel` 内部算一个 `adjustedElapsed`，`currentIndex` 和逐字进度都基于它：

```swift
let adjustedElapsed = max(0, elapsed + offset)
```

点某句跳转时要反向抵消，否则跳过去偏半拍：

```swift
let target = max(0, line.time - offset)
```

这样就形成闭环：调准一次，下次播放自动记住。


### 24. 按行自动对齐

整首偏移治不了"越唱越偏"，所以再上一层：给每句单独算时间。

**① 解码**：`AVAssetReader` 解成 8kHz 单声道 16-bit PCM，按 160 采样（20ms）一帧算 RMS →
得到一条能量曲线。4 分钟的歌约 12000 个数，内存和耗时都可忽略。

**② 找起音点**：

```
一阶差分 → 半波整流 max(0, e[i] - e[i-1]) → 三点平滑
→ 阈值 = mean + 0.9 * std → 局部极大值，最小间隔 0.22s
```

**③ DP 对齐**：每句在 ±1.6 秒内取候选起音点（加一个"原地不动"的兜底候选，惩罚 0.32），
代价函数两项：

```swift
代价 = |起音点 - 原时间| * 0.9                      // 别跑太远
     + |(与上一句的间隔) - 原间隔| * 0.55            // 保持原有节奏感
```

第二项是关键——只有第一项的话，鼓点一响就会被吸走。DP 保证路径单调递增，最后再兜底一次
`result[i] = max(result[i], result[i-1] + 0.05)`。

**④ 存哪**：`LyricAlignStore`，UserDefaults `soda.lyricAlign.v1`，存 `[songID: 每句新时间]`。
渲染时 `LyricsPanel` 优先用对齐时间，逐字标签的偏移量按同一 delta 平移：

```swift
let delta = newTime - line.time
LyricLine(time: newTime, text: line.text,
          words: line.words.map { LyricWord(text: $0.text, time: $0.time + delta) })
```

**⑤ 和整首偏移的关系**：粗调（offset）+ 细调（逐行）叠加生效，两者互不覆盖，可以随时清除其中一个。

**音频从哪来**：优先用已下载的文件；没下载就把 `song.audioURL` 临时下一份到 tmp 分析完即删。
如果歌曲是外部音源且还没解析出直链，会提示"先播放或下载一次"。

> 局限：起音点检测对纯钢琴/弦乐这种没有明显瞬态的歌效果一般；
> 说唱、电子、鼓点清楚的歌效果最好。


### 25. 插件账号登录

MusicFree 插件的账号契约（实测 `netease-source 1.9.64` 得到）：

```
userVariables: [{ key, name, hint }]   → cookie 输入项，通过 env.userVariables 注入
loginMethods:  [{ key, name }]         → 登录方式（目前都是 qrcode）
getLoginSession()      → { session, qrText, expiresIn, hint }
pollLoginStatus(session) → { status, session?, accountInfo? }
getAccountInfo()       → { nickname, avatar, vipType }
```

于是分两条路：

**① Cookie / 变量**：按 `userVariables` 渲染输入框（`hint` 原样显示，插件自己会写清楚
"选填/必填""哪来的 cookie"）。保存后写进 `MFAccountStore`，并 `invalidateRuntime()`
让下次调用重建 JSContext —— 因为变量是在**建上下文时**通过 `env.userVariables` 注入的。

**② 扫码**：`getLoginSession()` 拿 `qrText`，用 CoreImage 的 `CIQRCodeGenerator` 生成二维码
（白色底 + `interpolation(.none)`，不然糊），然后每 2 秒 `pollLoginStatus(session)`：

```swift
case "success", "ok", "logged_in":  保存 session + accountInfo，重建 runtime
case "fail", "failed", "expired":   提示换一张
default:                            继续等
```

**会话落盘**：`MFAccountStore`（UserDefaults `soda.mfAccounts.v1`）存
`session` / `nickname` / `avatar` / `variables`。冷启动后第一次调用插件时会带上这些变量重建上下文。

UI 在「MusicFree 插件」右上角的人像按钮：未登录是空心，登录后变绿；
插件胶囊上也会多一个小人标记。

> 说明：这几个平台的登录态是**插件自己维护**的，我们只负责把 cookie/会话喂给它。
> 有些插件不登录也能出链（走第三方备源），登录主要是为了高码率和自己的歌单。


### 26. 我的歌单（getUserPlaylists）

登录之后，「MusicFree 插件」右上角多一颗列表按钮 → 弹出这棵树：

```
我的歌单（NavigationStack）
 ├─ 我喜欢的音乐   423 首   ›
 ├─ 每日推荐       30 首    ›
 └─ …
        └─ 点进去 → getMusicSheetInfo → 歌曲列表 → 点一首直接播
```

**签名不统一怎么处理**：不同插件的 `getUserPlaylists` 参数顺序不一样，所以按顺序试：

```swift
result = try await call(..., "getUserPlaylists", args: [page])
if (result as? [String: Any])?["data"] == nil, let session {
    result = try await call(..., "getUserPlaylists", args: [session, page])
}
```

第一个参数是 page 时第二句不会被触发；是 session 时第一句必然拿不到 `data`，自然落到第二句。
出错也会用同样方式重试一次，比猜签名稳。

**冷启动恢复登录态**：新上下文里插件是"未登录"的，所以第一次调歌单接口前先喂一次会话：

```swift
if let session = account?.session {
    _ = try? await call(..., "pollLoginStatus", args: [session])
}
```

每个插件每个进程只做一次（`restoredPlugins`），`invalidateRuntime` 时清掉。

**播放复用**：抽了 `MFBridge`（`makeSong` / `register` / `paletteHex`），搜索页和歌单详情共用一套，
所以从歌单播的歌一样会进历史、能收藏、能入队，重播走 `resolveWithMusicFree`。


### 27. 播放全部 + 全部下载

歌单详情顶部加一条操作栏。

**播放全部**：不预先解析 URL，只把整个歌单注册成 Song 塞进队列：

```swift
let songs = tracks.map { MFBridge.register($0, pluginID: plugin.id) }
player.play(songs[0], queue: songs)
```

好处是不用等 N 次网络请求——播到第几首才解析第几首，由 `load(song)` 里的外部歌分支
（`resolveWithMusicFree`）负责。20 首的歌单点下去 0.2 秒就开始放第一首。

**加入队列**：`player.enqueue(contentsOf:)`，逐个跳过已在队列里的，一个 toast 报数量：

```
已加入 38 首到播放队列
```

不打断当前播放，也不替换队列——和「播放全部」是两个语义。内置歌单详情页的第三颗圆按钮也换成了这个
（之前那颗只是个假 toast）。

**全部下载**：这个必须预先解析，因为 `DownloadManager` 要 url：

```
for (i, track) in tracks {
    已下载 → 跳过
    解析直链 → song.audioURL = url → downloads.start(song, headers:)
    按钮上实时显示 "12/42"
}
结束时 toast：已加入 38 首 · 跳过 3 首 · 失败 1 首
```

注意是**串行**解析的：并发 40 个 `getMediaSource` 会被平台限流，串行虽然慢一点但稳。

顺带给 `DownloadManager` 加了请求头支持（`start(_:headers:)`），
因为有些 CDN 校验 Referer——不带头直接 403，下载下来是个 403 页面。


### 28. 洛雪协议补全：lyric / pic / search / crypto / 降级

**① `lyric` / `pic` action**

```swift
resolveLyric(song:) → request(source, action:'lyric', info:{musicInfo})
resolvePic(song:)   → request(source, action:'pic',   info:{musicInfo})
```

先看音源有没有声明这个 action（`capabilities[].actions`），没声明直接返回 nil，不发请求。
拿到的 LRC 进 `LXAssetStore`（UserDefaults `soda.lxAssets.v1`），下次播放前 `applyCachedLXAssets`
直接套用，不用再问一次。

因为 `Song.lyrics` 是 `let`，改歌词只能整条换——所以加了 `Song.replacing(lyrics:coverURL:)`，
换完再写回 `currentSong` 和 `queue` 里那份。

**② `search` action**

调试台多了「源内搜索」：输入歌手/歌名 → `request(source, action:'search', info:{keyword, page, type:'music'})`
→ 结果列表点一条，**自动把那条原始 JSON 填进 musicInfo**，省掉手抄。

这也是为什么之前"没有真实 musicInfo"是个死结——现在只要音源声明了 `search` 就能自己产。

**③ 运行时补丁：`lx.currentScriptInfo`**

实测中发现新版音源开局就读 `lx.currentScriptInfo.version`，没有就直接
`TypeError: Cannot read properties of undefined`。所以运行时现在会按导入文件里的
`@name / @version / @author / @description` 造一个对象塞进去：

```swift
let scriptInfo = JSValue(newObjectIn: context)!
scriptInfo.setObject(source.name, forKeyedSubscript: "name")
scriptInfo.setObject(source.version, forKeyedSubscript: "version")
...
lx.setObject(scriptInfo, forKeyedSubscript: "currentScriptInfo")
```

**④ `utils.crypto`**

LX 的签名常用 md5 / AES，所以给运行时补了这个对象：

| API | 实现 |
|---|---|
| `md5(str)` / `sha1(str)` | CommonCrypto |
| `aesEncrypt(buf, mode, key, iv)` | CommonCrypto CCCrypt，CBC/ECB，返回 ArrayBuffer |
| `aesDecrypt(...)` | 同上 |
| `randomBytes(n)` | Math.random 生成 |

ArrayBuffer ↔ base64 的转换在 JS 里手写（不依赖 btoa），mode 字符串里含 `ecb` 就走 ECB。
**没做 RSA** —— 用到它的音源会抛错，错误信息是明确的。

> 实测记录（`tools/probe-lx-search.mjs`）：拿公开音源跑，先是报 `utils.crypto` 缺失，
> 补上之后又报 `currentScriptInfo` 缺失——两个都是运行时缺口，现在都补了。
> 该音源补完后可正常加载，但它在 Node 探针里没有注册 request 处理器（大概率还有别的
> 运行时依赖），所以 `search` 的真实链路还没验证到端到端。

**⑤ 多源自动降级**

```swift
resolveMusicURLWithFallback(song:)  // 指定源 → 其余启用源，第一个出链就返回
```

- 顺序：`song.jsSourceID` 指名的源排第一，剩下按启用顺序；
- 只挑声明了 `musicUrl` 的源，平台 key 优先用 `song.jsSourceKey`；
- 全挂时把各源错误拼成一条抛出去（`酷我: xxx
QQ: yyy`），不再是笼统的"解析失败"。

播放链路已经切到这一个入口，所以缓存的直链过期后回退时也会自动跨源。


### 29. 登录态过期的主动提示

**① 主动校验**：进「MusicFree 插件」页时，对每个已登录插件跑一次
`getAccountInfo()`（`verifyAccount`）。

```swift
if let info = await accountInfoDetailed(...){ clearExpired; return true }
if error 像 auth 错误 { markExpired; return false }
// 网络错误不下结论，保持原状
```

关键是**别把网络错误当成掉登录**——否则地铁里进一次页面就把所有账号标红了。

**② 被动识别**：歌单、播放、搜索播放这些会经过插件的调用，catch 里都过一遍
`MFAccountStore.looksLikeExpired(text)`（关键词：登录 / cookie / token / 401 / 失效 / 过期），
命中就 `markExpired`。

**③ 提示长什么样**：插件页顶部一条黄色横幅

```
⚠️ 网易云音乐 登录已过期
   重新扫码或换 Cookie 才能拿到高码率和私人歌单      [重新登录]
```

点「重新登录」直接开账号面板。歌单页的错误也改写成「登录已过期，回上一页点重新登录」，
不再甩一句插件原文。重登成功时 `saveSession` 会顺手把 `expired` 清掉。


### 30. 队列整条可拖 + 播放页阻尼

**队列**：原来分成「正在播放 / 接下来播放」两段，`.onMove` 只在第二段生效，所以拖不过当前歌。
现在合并成一个 `ForEach(player.queue)`：

```swift
ForEach(player.queue) { queueRow($0) }
    .onMove { player.moveQueue(from: $0, to: $1) }
    .onDelete { ... }

// 当前歌那一行锁住
queueRow(song).moveDisabled(isCurrent).deleteDisabled(isCurrent)
```

`moveQueue` 就是 `queue.move(fromOffsets:toOffset:)`——因为 `queue` 是 `@Published`，
拖完 UI 立刻重排，播放不受影响（currentSong 按 id 找，不靠下标）。
当前行自带「播放中」胶囊，所以合并后视觉信息没丢。

**下拉收起**：原来是线性的 `dragOffset = translation.height`，拖多远跟多远，手感发飘。现在是橡皮筋：

```swift
private func damped(_ raw: CGFloat) -> CGFloat {
    let knee: CGFloat = 240
    if raw <= knee { return raw }
    return knee + (raw - knee) * 0.32      // 超过 240 之后按 1/3 跟手
}
```

配合两个细节：

- 拖动时页面整体 `scaleEffect(1 - progress * 0.055)`，手指往下拉页面略微缩小；
- 松手判定用 `translation > 120 || predictedEnd > 340`，**收回用 `interpolatingSpring(stiffness: 240, damping: 26)`**，
  甩得快也会顺势弹回；确认要关则先 `easeIn(0.2)` 滑出屏幕再置 `isPlayerPresented = false`，避免生硬闪没。


### 31. 手动导入本地 .lrc

入口在歌词校准面板（播放页那颗「校准」胶囊）里，多了一行「导入 .lrc」。

**编码**：中文 LRC 老文件经常是 GB18030，所以先试 UTF-8，失败再回落：

```swift
let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
    CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
```

顺手剥掉 UTF-8 BOM，不然第一句的 `[00:12.00]` 会被污染。

**存哪**：还是 `LXAssetStore`，但多一个 `manual` 标记：

```swift
func saveLyric(_ lyric: String, songID: String, manual: Bool = false)
```

**优先级**：`manual == true` 时插件不再覆盖——`fetchLyricsIfNeeded` 开头就 `guard !isManual(song.id)`，
否则你刚导入的歌词播到下一首又会被插件拉走。面板上会显示「当前用的是手动导入的歌词（插件不会再覆盖）」，
旁边一颗「移除」可以退回插件歌词。

**立刻生效**：`applyManualLyric` 解析完直接替换 `currentSong` 和队列里那份，
不用退出重进（`lyrics` 是 `let`，所以走 `Song.replacing(lyrics:)` 整条换）。


### 32. 灵动岛 + 锁屏实时活动

**结构**：多了一个 `SodaMusicWidget` extension target（`com.apple.widgetkit-extension`），
`tools/gen-xcodeproj.mjs` 现在会生成双 target 工程：App + 扩展，
并且带 `PBXCopyFilesBuildPhase`（dstSubfolderSpec 13）把 `.appex` 嵌进 App。

**共享契约**：`SodaMusic/Shared/PlaybackActivity.swift` 同时被两个 target 编译——
所以里面**不能引用 App 专有类型**（Soda 主题、AudioPlayerManager 都不行），
颜色工具自己带了一份 `LiveColor`。

```swift
struct PlaybackActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title, artist: String
        var isPlaying: Bool
        var startedAt: Date      // 关键：进度条靠它自己走
        var duration: Double
        var coverHex: UInt32
        var symbol: String
    }
    var songID: String
}
```

**不按秒推更新**：锁屏那张卡片的进度条是

```swift
ProgressView(timerInterval: startedAt...startedAt.addingTimeInterval(duration), countsDown: false)
```

系统自己走，App 只在**换歌 / 播放暂停**时才 `activity.update(...)`。省电，也不容易被限流。

**生命周期**（`LiveActivityManager`）：
换歌 → `end()` 旧的 + `request()` 新的；暂停 → 只 update；没歌了 → end。

**三态布局**：

| 位置 | 内容 |
|---|---|
| 锁屏卡片 | 封面色块 + 歌名/歌手 + 自动进度条 + 时间 + 「汽水音乐」 |
| 灵动岛展开 | 左封面、右播放状态+时间、中间歌名歌手、底部进度 |
| 灵动岛紧凑 | 左 `waveform`、右 播放/暂停图标 |
| 灵动岛最小 | 一个音符 |

**开关**：App 的 Info.plist 加了 `NSSupportsLiveActivities = YES`（走 `INFOPLIST_KEY_` 构建设置）。

> 验证要求：模拟器 iOS 16.1+ 或真机，锁屏后能看到卡片；杀进程后活动会被系统回收。


### 33. 音效：5 段均衡器

**为什么不用 AVAudioEngine**：播放器是 AVPlayer（要接远程直链、HLS），换引擎等于把整条链路重写。
`MTAudioProcessingTap` 可以挂在 `AVPlayerItem.audioMix` 上，原地处理 PCM，代价最小。

**信号链**

```
AVPlayer → (tap) → 60Hz → 230Hz → 910Hz → 3.6k → 14k → 输出
                   每个频段一个 RBJ peaking biquad（DF-I）
```

系数用 RBJ cookbook：

```swift
let A = pow(10, gainDB / 40)
let alpha = sin(w0) / (2 * q)
b0 = 1 + alpha*A;  b1 = -2cos(w0);  b2 = 1 - alpha*A
a0 = 1 + alpha/A;  a1 = -2cos(w0);  a2 = 1 - alpha/A
```

**格式兼容**：只处理 Float32。非交错（一个 buffer 一个声道）和交错（一个 buffer 多声道）都走同一套状态数组，
每个声道每段各自维护 `z1/z2`，否则左右声道会串味。

**关键取舍——什么时候重载**：

| 操作 | 是否重建 item |
|---|---|
| 调某一段增益 / 换预设 | ❌ 不重建。tap 用的是同一个 `EQTapBox`，改系数立刻生效 |
| 打开 / 关闭音效 | ✅ 重建。要挂载或摘掉 tap，只能换 item |

一开始我把两者都做成重建，结果**拖滑杆每动一下音频就重启一次**。改成实时改系数之后手感才对。

**预设**：原声 / 流行 / 摇滚 / 古典 / 人声 / 低音 / 夜间，每个是 5 个 dB 值。
手动拖滑杆会自动把预设名切回「原声」并保持 `enabled`。

**增益归零 = bypass**：`box.set` 时如果五段都接近 0，直接把 `bypass = true`，不做浮点运算。


### 34. 存储空间管理

**统计口径分三类**：

| 来源 | 算法 |
|---|---|
| 下载音频 / 插件 / 音源 | `FileManager.enumerator` 遍历目录累加 `fileSize` |
| 直链缓存 / 歌词缓存 / 收藏历史 / 账号 | `UserDefaults.data(forKey:).count`（编码后长度） |
| 外部歌库 | `Documents/external-songs.json` 的文件大小 |

八项各自独立算，加起来就是总量。

**分段占比条**：一个 `GeometryReader` 里按占比铺矩形，每项一个颜色
（绿=下载、紫=插件、蓝=音源、黄=歌词、橙=直链、粉=外部歌库…），
`width > 0.6` 才画，避免小到看不见的碎片把条撑乱。

**清理**：每项带一个可选的 `clear` 闭包，点「清理」先弹确认（显示要删多少字节），
确认后执行 → `refresh()` 重算。`收藏 / 播放历史` 那行故意没有 `clear`——
里面是用户资产，误删代价太大，要清走设置里的「清除本地收藏」。

**顺带补的 API**：`ExternalLibrary.clearAll()`、`MFAccountStore.clearAll()`。


### 35. AutoMix：交叉淡入淡出

**为什么必须两个播放器**：淡入淡出意味着两首歌同时出声，单 `AVPlayer` 做不到。
所以 `avPlayer` 继续当"当前"，另起一个 `incomingPlayer` 放下一首。

**流程**

```
快结束时（duration - fadeSeconds）
  → 预取的下一首已经解析好地址
  → incomingPlayer 音量 0 起播
  → 24 步定时器：当前 1→0，新的 0→1
  → 归零完成：teardown 旧的 → 把新的顶上（重新挂 observer）→ currentSong 换人
```

**预取**：在 `attach()`（也就是每次起播）时就异步把下一首的地址解析好，
优先级和 `load()` 一致：本地下载 → 直链缓存 → 自带 audioURL → MusicFree → 洛雪。
淡入那一刻如果还没预取到，就跳过 crossfade 走正常切歌，不会卡住。

**两个 must-fix（都是真踩出来的）**

1. `completeCrossfade` 里必须**先清 crossfade 状态再 teardown**——
   `teardownAudio()` 会调 `cancelCrossfade()`，而后者会 `pause()` 刚淡进来的播放器，
   顺序反了就是"淡入完成的瞬间音乐停住"。
2. 淡入过程中要屏蔽 `handleFinish()`，否则尾巴那 0.2 秒会触发一次 `next()`，
   和 crossfade 打架，结果是连跳两首。

**限制**：随机播放不参与（提前不知道下一首是谁）；单曲循环也不参与。


### 36. 主搜索页接在线源

以前 `SearchScreen` 只搜内置那 6 首——搜什么都能命中，其实没什么用。现在**本地结果后面接一段在线结果**。

**流程**：

```
输入变化 → 450ms 防抖 → MusicFreeEngine.search(pluginID:keyword:)
  ├ 有插件：请求 → 结果列表（封面/时长/歌手）
  └ 没插件：显示「去 我的 → MusicFree 插件 导入一个源」
```

防抖 450ms 是关键：不防抖的话打「周杰伦」三个字会发三次请求，接口容易 429。

**结果区**：本地结果照旧排在前面，下面接「在线 · 酷我音乐」小节，点一首：

```swift
let source = try await MusicFreeEngine.shared.mediaSource(pluginID:music:)
player.playExternal(MFBridge.register(music, pluginID:), url: source.url, headers: source.headers)
```

和 MusicFree 页走同一条路——所以搜到的歌一样能进历史、收藏、队列，长按还能「加入播放队列」。

**空状态让位**：本地没结果但在线有结果（或正在搜）时，"没有找到"那块会被 `EmptyView()` 顶掉，
不然会出现"上面说没找到、下面列了 20 首"的尴尬。

**错误处理**：如果插件报的是登录类错误（`looksLikeExpired`），会 markExpired 并提示去重新登录。


### 37. 播放偏好：音质 / 仅 Wi-Fi / 队列记忆

三件小事一起做了，都归在「我的 → 设置」里。

**① 音质偏好**（标准 128k / 高品质 320k / 无损 FLAC）

不同协议的音质字段不一样，所以做了两层映射：

```swift
var lxCode: String { rawValue }                     // 洛雪：128k / 320k / flac
var musicFreeCode: String {                          // MusicFree：low / standard / high / super
    case .k128: return "low"
    case .k320: return "high"
    case .flac: return "super"
}
```

生效点：`resolveMusicURLWithFallback(song:quality:)` 和 `mediaSource(pluginID:music:quality:)`，
包括 AutoMix 的预取路径——否则预取会用默认码率，淡入时音质突然掉一档。

**② 仅 Wi-Fi 下载**：`NWPathMonitor` 监听网络类型，`blocksDownloadNow` 判断是否拦。

```swift
if PlaybackSettings.shared.blocksDownloadNow { return .needsWiFi }
```

`DownloadStartResult` 新增 `.needsWiFi`：单曲下载弹「连上 Wi-Fi 再下」，歌单批量下载会中止并在结果里写「需要 Wi-Fi」。

**③ 队列持久化**：`LibrarySnapshot` 多存 `queueIDs` + `queueCurrentID`。

```swift
queue = restored
if let current = restored.first(where: { $0.id == snap.queueCurrentID }) {
    currentSong = current    // 恢复成暂停态，不自动播
}
```

只存 id 不存整条 Song，恢复时用 `allSongs` 反查——查不到的（比如已经删掉的 MusicFree 歌）自动跳过。
顺手的好处：冷启动进来 MiniPlayer 直接显示上次那首。


### 38. 多平台账号管理

以前登录入口埋在每个插件的账号面板里（要点进 MusicFree 页 → 选插件 → 点人像），
现在「我的 → 账号管理」一页看全。

**一行一个平台**，状态三态：

| 状态 | 右侧按钮 | 说明文字 |
|---|---|---|
| 未登录 | 绿底「登录」 | 未登录 · netease |
| 已登录 | 灰底「管理」 | 昵称 · 3 分钟前登录 |
| 已过期 | 绿底「重登」 + 黄色「过期」角标 | 登录态已失效，点右侧重新扫码 |

平台色是标定的：网易红、QQ 绿、酷狗蓝、酷我橙、咪咕紫、汽水绿，认得快。

**顶部三个统计胶囊**：已导入 / 已登录 / 已过期，一眼知道有几个要处理。

**复用登录面板**：点任意一行直接 `sheet` 弹出原来那个 `MFAccountSheet`，
扫码、Cookie、退出都在里面，没有第二套实现。

**一键全退**：底部红字按钮 + 二次确认，清 `MFAccountStore` 并把所有 runtime 置为脏
（`invalidateRuntime`），下次调用就会重建上下文、cookie 不再注入。

**入口显示进度**：「我的 → 账号管理  2/4」，一眼看出几个平台登录了。


### 39. 自建歌单

**只存 id 不存 Song**：`UserPlaylist.songIDs` 是一串字符串，播放时用
`player.allSongs`（内置 6 首 + 外部库）反查。跟「队列持久化」同一套思路——
歌的信息只有一份，删了歌也不会留下脏数据。

```swift
func songs(in playlist: UserPlaylist, allSongs: [Song]) -> [Song] {
    let map = Dictionary(allSongs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return playlist.songIDs.compactMap { map[$0] }
}
```

**三个入口**：

| 入口 | 说明 |
|---|---|
| 我的 → 我的歌单 | 列表、新建（弹框输名字）、重命名、删除 |
| 歌单 / 歌手页的行 → 长按「⋯」 | 加入歌单 / 加入队列 / 喜欢 |
| 搜索结果（在线）长按 | 加入歌单 |

**行内「⋯」原来是假按钮**：点了只弹「已加入播放队列」的 toast，什么也没做。
这次顺手换成真的 `Menu`，三个动作都通了。

**加入歌单面板**：列出所有自建歌单，已经在里面的打勾并禁用，右上角可以「新建」并直接加进去。

**详情页**：播放全部 / 加入队列 / 左滑移出 / 右上角进编辑态拖拽排序。

**注册保证**：从搜索结果加歌时，sheet 打开会先 `MFBridge.register(...)` 把歌写进外部库，
否则歌单里存的 id 反查不到歌（会显示为空）。


### 40. 本地音乐导入

以前 App 只能播内置 6 首 + 在线源，自己手机里的歌一首也放不了。现在补上了。

**导入链路**

```
文件选择器（UTType.audio，可多选）
  → 复制进 Documents/LocalMusic/<uuid>.<ext>
  → AVURLAsset.load(.commonMetadata) 读 title / artist / album / duration
  → 封面 artwork 取 dataValue 存成 artwork/<uuid>.jpg
  → 写进 LocalMusic 的 index.json
```

**为什么单独一个库**：`ExternalLibrary` 存的是"怎么去解析"（插件 id + 原始 JSON），
本地歌存的是"文件在哪"，清理方式也不一样（一个清缓存，一个删文件）。混在一起后面会互相拖累。

**接入全局**：`player.allSongs` = 内置 + **本地** + 外部库。

```swift
var allSongs: [Song] {
    var result = MockData.songs
    result += LocalMusicLibrary.shared.songs
    result += ExternalLibrary.shared.songs
    return result
}
```

于是本地歌自动获得：搜索能搜到、能收藏、能进自建歌单、能进队列、能被 AutoMix 预取。

**搜索页顺手改了**：原来是 `MockData.songs` 过滤，现在用 `player.allSongs`——
导入的歌在搜索里立刻能看到，不然用户会觉得"导了没反应"。

**播放**：本地歌的 `audioURL` 就是沙盒文件路径，`load()` 里 `song.audioURL` 分支直接吃。

**删除**：单曲删除会连封面一起删；「清空」有二次确认。


### 41. 收听统计

**怎么计时**：一个 5 秒心跳，只在「正在播放 + 有当前歌」时累加。

```swift
guard player.isPlaying, let song = player.currentSong else { return }
snapshot.daily[todayKey, default: 0] += 5
snapshot.perSong[song.id, default: 0] += 5
snapshot.perArtist[song.artist, default: 0] += 5
```

为什么不用 `elapsed` 差值：seek、切歌、AutoMix 交叉淡入都会让 elapsed 跳变或倒退，
差值法会把这些算成听歌时长。心跳法笨，但不会被这些边界情况污染。

**落盘节流**：每 6 次心跳（30 秒）写一次 UserDefaults，不是每 5 秒一次。

**三个视图**：

| 区块 | 内容 |
|---|---|
| 最近 7 天 | 总时长 + 今天时长 |
| 柱状图 | 7 根柱子，今天高亮，柱顶标精简时长（`2.1h` / `45m`） |
| 最常听 | 歌曲 Top5（可点播）+ 歌手 Top5（横向占比条） |

**连续天数**：今天不足 60 秒就从昨天开始算，避免"今天刚打开就断签"。

**反查**：`perSong` 只存 id，展示时用 `player.allSongs` 映射——
和队列、自建歌单同一套思路，歌删了自动从榜上消失。



### 42. 外接设备接入时自动亮歌词

接上蓝牙耳机 / 音箱 / 车机 / AirPlay，声音就不在手机上了——这时候用户多半在看屏幕以外的东西，
把歌词亮出来更合理。

**怎么判断**：`AVAudioSession.routeChangeNotification` + 读 `currentRoute.outputs`：

| portType | 判定 |
|---|---|
| `bluetoothA2DP / HFP / LE` | 外接 |
| `headphones / headsetMic` | 外接（有线） |
| `airPlay / carAudio / usbAudio` | 外接 |
| `builtInSpeaker / builtInReceiver` | 不是 |

**只响应"从无到有"**：`handleRouteChange` 里比较 `wasExternal`，避免在蓝牙上来回切歌时反复弹。

**触发动作**（`handleExternalAudioConnected`）：

```swift
isPlayerPresented = true
lyricFocusToken = UUID()      // PlayerScreen onChange 到就切 .lyric
show(toast: "AirPods Pro 已连接 · 自动切到歌词")
```

用 UUID 而不是 Bool 当触发器：连续两次接上同一个设备也能触发（值每次都变）。

**顶栏徽标**：接上后播放页标题下面多一行

```
🎧 AirPods Pro · 来自「气泡星球」
```

AirPods 类用 `airpodspro` 图标，音箱类用 `hifispeaker.2`。

**可关**：「我的 → 蓝牙时自动显示歌词」，默认开。关掉就只留徽标，不抢界面。


### 43. 与其他应用同时播放

默认 `AVAudioSession.Category.playback` 是**独占**的：一开播就把别人的声音打断。
现在给了三档：

| 模式 | CategoryOptions | 效果 |
|---|---|---|
| 独占（默认） | `[]` | 打断其他 App，老行为 |
| 与其他应用同时播放 | `.mixWithOthers` | 两边一起出声 |
| 降低其他应用音量 | `.duckOthers` | 别人音量自动压小，我们结束后恢复 |

**切换时要先释放再重新拿**，否则从 `.duckOthers` 切回独占时，被压低的别人音量不会恢复：

```swift
try? session.setActive(false, options: [.notifyOthersOnDeactivation])
try? session.setActive(true)
```

代价是切换瞬间有个几毫秒的断音，但换来的是状态干净。

**接线**：`PlaybackSettings.onMixModeChanged` → `player.applyAudioSessionMode()`，
设置里选完立刻生效，不用重开 App。`resume()` 里的 `setActive(true)` 会沿用当前 category 的 options。

**入口**：「我的 → 与其他应用同时播放」，弹框里三选一，当前项带 ✓。


### 44. 缓存上限管理

三块会无限长胖的缓存各给一条线，超了按 LRU 自动淘汰，不用手动清。

| 缓存 | 默认上限 | 淘汰依据 |
|---|---|---|
| 直链（LinkCache） | 300 条 | `savedAt` 最旧优先 |
| 歌词 / 封面（LXAssetStore） | 500 首 | `fetchedAt` 最旧优先 |
| 下载音频 | 2 GB | 已完成里 `createdAt` 最旧优先 |

**写入即执行**：`LinkCache.store` / `LXAssetStore.saveLyric` / `DownloadManager` 完成回调的末尾
都会拿 `CachePolicy.shared` 的线跑一次 `enforceLimit`，所以不需要后台定时任务。

**两条保护规则**（都是实际会踩的）：

```swift
.filter { $0.value.manual != true }        // 手动导入的 .lrc 不参与淘汰
```

```swift
for item in finishedItems.sorted(...) {    // 只动"已完成"
    guard total > max else { break }
}
```

- 手写/导入的歌词是用户劳动成果，不能被 LRU 吃掉；
- 下载只淘汰 `.finished`，正在下和已暂停（有续传数据）的一律不动。

**UI**：「我的 → 缓存上限」，三组胶囊选项（含「不限」），顶部显示当前实际条数 / 占用，
底部有「立即按上限清理」和上次自动清理的摘要。


### 45. 在线导入 + 内置示例源

以前只能先下载 `.js` 到「文件」App 再导入，绕一圈。现在两个体系都是三种导入方式：

| 体系 | 导入方式 |
|---|---|
| 洛雪音源 | 从文件 / **从链接** / **试用内置示例** |
| MusicFree 插件 | 从文件 / **从链接** |

**从链接**（`RemoteSource`）：

```swift
let (temp, response) = try await URLSession.shared.download(from: url)
// 校验：必须 http(s)、状态码 2xx、非空、< 8 MB
```

下载到临时文件后，**复用原来的本地导入函数**，所以导入逻辑只有一份：

```swift
let temp = try await RemoteSource.download(urlString)
defer { RemoteSource.cleanup(temp) }
return try importSource(from: temp)
```

8 MB 上限是针对脚本的合理值——真音源最大也就 1 MB 左右，超了多半是下到了 HTML 错误页。

**内置示例源**：`examples/demo-source.js` 复制进 `SodaMusic/Resources/`，
打包进 App；点「试用内置示例源」就从 Bundle 读出来装进沙箱。

它是给新用户看的：装上立刻能在「音源管理」看到能力表、进调试台玩解析，而不是面对空白页发呆。

**生成器要配套**：`gen-xcodeproj.mjs` 原来只认 `.swift` 和 `.xcassets`，
现在多了 `.js` 分支（作为 resource 进 Resources 阶段）——顺带修了一个真 bug：
PBXBuildFile 段只枚举了 swift + xcassets，导致新加的 js 资源被 Resources 阶段引用却没有定义，
`check-pbxproj` 直接报「引用了未定义的 ID」。

---

## 五、接真实音频（3 种方式）

**A. 打包本地音频**

1. 把 `song.mp3` 拖进 Xcode（勾 Copy items if needed / target SodaMusic）。
2. `audioURL: Bundle.main.url(forResource: "song", withExtension: "mp3")`

**B. 网络音源**

```swift
audioURL: URL(string: "https://your-cdn.com/summer-soda.m4a")
```

> ATS 要求 HTTPS。必须 HTTP 就在 Info 里加 `NSAppTransportSecurity → NSAllowsArbitraryLoads = YES`（仅调试）。

**C. 接自己的后端**：把 `MockData.songs` 换成一个 `async` 拉取，字段对齐即可，UI 一行不改。

播放内核两条通道：

- 有 `audioURL` → `AVPlayer` + `addPeriodicTimeObserver`（0.1s 回写），时长从 `asset.load(.duration)` 异步取；
- 没有 → `Timer` 演示时钟，进度、歌词、自动下一首照常工作。

所以：**工程不带任何音频也能把交互全验证完**，接音源只改一行。

---

## 六、改配色 / 改风格

```swift
// SodaTheme.swift
static let accent = Color(hex: 0x3BE87B)   // 汽水绿，改这行全站换色
static let bg     = Color(hex: 0x08080A)
static let like   = Color(hex: 0xFF4D6D)
static let star   = Color(hex: 0xFFC94D)
```

字体走 `Font.soda(size, weight)`（`design: .rounded`），想要更原生就把 `.rounded` 改成 `.default`。

---

## 七、状态速查

- 播放 / 暂停、上一首下一首、拖进度：`AudioPlayerManager`
- 点赞 / 收藏（**会落盘**）：`likedIDs` / `collectedIDs` / `collectedPlaylistIDs` / `toggleCollectPlaylist(_:)`
- 最近播放（会落盘，最多 30 条）：`recentSongIDs` / `recentSongs`
- 播放模式（会落盘）：列表 → 单曲 → 随机，`repeatMode`
- 队列：`queue` / `upNext` / `playNext(_:)` / `moveInQueue(id:by:)` / `removeFromQueue(id:)` / `clearUpNext()`
- 下载：`DownloadManager.shared.start(song)` / `.remove(id:)` / `.localURL(for:)` / `.totalBytes`
- 历史：`recentSongIDs` / `recentAt` / `recentSongs(in:)` / `clearHistory()`
- 外观：`appearance`（`.dark/.light/.system`）/ `cycleAppearance()`，RootView 靠它设 `preferredColorScheme`
- 歌词：`LyricsParser.parse(lrcText)` → `[LyricLine]`（每行带 `words` 逐字时间戳）
- 续传：`DownloadManager.pause(_:)` / `.resume(song)` / `.hasResumeData(_:)`
- 音源：`JSSourceEngine.shared.importSource(from:)` / `.activeSourceID` / `.resolveMusicURL(song:)`
- 全屏播放器开关：`isPlayerPresented`
- 清空本地数据：`resetLibrary()`
- Toast：`player.show(toast:)`

---

## 八、pbxproj 是脚本生成的

`tools/gen-xcodeproj.mjs` 递归扫描 `SodaMusic/SodaMusic/`，自动建分组、挂 Sources/Resources，ID 用 `sha1(路径)` 前 24 位固定。
加删 `.swift` 之后重跑：

```bash
node tools/gen-xcodeproj.mjs
```

---

## 九、自检与体检

没有 Xcode 的机器（比如 Windows）上能跑的三条命令：

```bash
node tools/gen-xcodeproj.mjs     # 重新生成工程（加/删 Swift 文件后必须跑）
node tools/check-pbxproj.mjs     # 工程结构：ID 引用、阶段、target 是否完整
node tools/check-project.mjs     # 源码体检：括号、重复类型、路由分支、行尾、危险标记
```

还能跑的音源探针：

```bash
node tools/probe-lx.mjs <源.js>          # 洛雪：API 访问统计 + 能力表
node tools/probe-lx-search.mjs <源.js>   # 洛雪：能力表 + 真发一次 search
node tools/probe-mf.mjs <插件.js>        # MusicFree：依赖 + search + 取链
```

`check-project.mjs` 会检查：顶层类型重名、括号平衡、`ProfileRoute` / `PlayerSheetRoute`
的每个 case 是否都有分支、CRLF 行尾、缺末尾换行、TODO / fatalError 残留、单例数量。

---

## 十、换图标 / 换名字

### 图标

当前图标是青色玻璃球 + 绿色音符，1024×1024，**RGB 无透明通道**。

`tools/make-icon.py` 负责把一张原图加工成 iOS 要的样子，做三件事：

1. 按「非纯白内容」自动裁掉四周白边
2. 原图如果自带圆角，用相邻边缘色把那四个角补上（不然会露出白角）
3. 缩放成 1024×1024 并强制 RGB（带 alpha 的话 App Store 拒包）

```bash
python tools/make-icon.py path/to/你的原图.png
# 原图圆角更圆/更方的话：--radius 0.163 调这个比例
```

输出直接覆盖 `SodaMusic/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`，
`Contents.json` 是 iOS 单尺寸格式，不用动。

> 不想用脚本也行：随便什么工具导出 1024×1024、**无 alpha**、**直角不要圆角**的 PNG，
> 同名替换即可（圆角部分交给 iOS 自己裁）。

### 名字

两个概念别搞混：

| 键 | 显示在哪 |
|---|---|
| `CFBundleDisplayName` | 主屏图标下面那行字 |
| `CFBundleName` | 系统内部/设置里的名字（默认跟 target 同名） |

名字在生成器顶部，**别去改 pbxproj**：

```js
// tools/gen-xcodeproj.mjs 第 22 行左右
const APP_DISPLAY_NAME = "Soda";
const WIDGET_DISPLAY_NAME = "Soda";
```

改完 `node tools/gen-xcodeproj.mjs` 重新生成。Widget 是独立常量，因为小组件列表里
显示的是扩展自己的名字。

---

## 十一、推送到 GitHub

仓库里已经准备好了：

| 文件 | 作用 |
|---|---|
| `.gitignore` | 排除 build / DerivedData / xcuserdata / *.ipa / 打包 zip / 探针临时文件 |
| `.gitattributes` | 统一 LF（这个仓库在 Windows 上被编辑过，不锁死会混进 CRLF） |
| `LICENSE` | MIT，作者占位符记得改成你自己 |
| `.github/workflows/check.yml` | push 时自动跑生成器 + 两个检查脚本 |

```bash
cd SodaMusic
git init -b main
git rev-parse --show-toplevel      # 必须显示 .../SodaMusic
git add .
git commit -m "feat: 仿汽水音乐 iOS 播放器（62 Swift 文件 / 15 屏视觉稿）"
git remote add origin git@github.com:<你的用户名>/<仓库名>.git
git push -u origin main
```

**`git rev-parse --show-toplevel` 这一步别跳**：如果上层目录已经是个 git 仓库
（比如放在 `C:\Users\你` 下），`git add .` 会加进那个仓库，而不是这里。

仓库体积约 9 MB，其中 `preview/` 的 PNG 占 7.8 MB。GitHub 单文件上限 100 MB，
完全没问题；如果嫌大，可以把 `preview/*.png` 加进 `.gitignore` 只留 HTML 源文件。

---

## 十二、生成 ipa

**需要 macOS + Xcode**——Windows 上编不了 Swift，本仓库只能在 Mac 上出包。

工程里已经带了共享 scheme（`SodaMusic.xcodeproj/xcshareddata/xcschemes/SodaMusic.xcscheme`），
所以命令行能直接 archive，不用先手动打开 Xcode 让它生成 scheme。

```bash
cd SodaMusic

# ① 未签名（拿给 Sideloadly / AltStore 重签用）
./tools/build-ipa.sh --unsigned

# ② 签名（development）
TEAM_ID=ABCDE12345 ./tools/build-ipa.sh

# ③ 其他分发方式
TEAM_ID=ABCDE12345 ./tools/build-ipa.sh --method ad-hoc
TEAM_ID=ABCDE12345 ./tools/build-ipa.sh --method app-store
```

产物统一在 `build/SodaMusic.ipa`。

**两种模式的差别**

| 模式 | 做什么 | 能不能直接装 |
|---|---|---|
| `--unsigned` | `CODE_SIGNING_ALLOWED=NO` 构建 → 把 `.app`（含 `.appex`）塞进 `Payload/` 打包 | ❌ 要用重签工具 |
| 默认 | `xcodebuild archive` → `-exportArchive` 带 ExportOptions | ✅ 取决于证书 |

`TEAM_ID` 在 [developer.apple.com](https://developer.apple.com/account) → Membership 里，
10 位大写字母数字。没登录过账号的话 `-allowProvisioningUpdates` 会失败。

**只想在模拟器跑**：不需要 ipa，`open SodaMusic.xcodeproj` 选模拟器 ⌘R 就行。

**Live Activity 注意**：`NSSupportsLiveActivities` 是 `INFOPLIST_KEY_` 构建设置，
如果 App Store 上架时被审核问起，说明是播放状态的实时活动即可。

---

## 十三、音源解析（多源竞速 + 直链探测）

音源不止一个，播放时不该一条道走到黑。这块照着一份成熟实现（Coda）重构过，
现在是这个流程：

```
load(song)
  ├─ 本地下载 → 直链缓存 → song.audioURL        （有就直接播）
  └─ 否则 PlaybackSourceResolver.resolve()
       ├─ 候选源：所有启用的洛雪脚本（+ mf- 歌的 MusicFree 插件）
       ├─ 排序：指定源优先 → 实测延迟快的在前 → 没测过的垫底
       ├─ 并行开跑，单源 8 秒超时、总 15 秒
       ├─ 每个源拿到地址后先 LinkProbe 探测
       │    └─ 试听片段（码率 < 48k）→ 判死，换下一个
       └─ 第一个能播的立刻返回，其余取消
```

### 三个新零件

| 文件 | 干什么 |
|---|---|
| `Audio/Sources/PlaybackSourceResolver.swift` | 并行竞速、超时、音质 token 选择、失败记忆接线 |
| `Audio/Sources/LinkProbe.swift` | `Range: bytes=0-41` 探 42 字节，判格式 + 估码率 + 挡试听 |
| `Audio/Sources/SourceLatencyStore.swift` | 测到的毫秒数持久化；顺带放着 `SourceFailureMemory` |

### 直链探测为什么必要

音源脚本经常返回"试听版"链接却**不报错**，表现是放 30 秒突然断，看着像播放器坏了。探测用
`Content-Range` 拿总字节数，除以时长估码率：

```swift
let kbps = byteCount * 8 / durationSeconds / 1000
if kbps < 48 { isTrial = true }   // 直接判死
```

服务器不肯给 Range 的（返回 200 也可能是好链）就不拦，**只在能确认是试听时拒绝**。

### 音质 token 的选择

洛雪脚本各自声明一堆 token（`128k/320k/flac/flac24bit`），不能硬要它没有的档：

```swift
// 在脚本声明过的档里，挑不超过期望的最高一档
let known = order.filter { declared.contains($0) }
return known.last { order.firstIndex(of: $0)! <= limit } ?? known[0]
```

以前我们对只声明 `128k` 的源也要 `flac`，必然失败；现在会自动降到它能给的档。

### 失败记忆

`SourceFailureMemory` 按 `(源, 歌, 档位)` 记 10 分钟：确认没戏的不再反复问。
超时**不记**——那是"这次网络不好"，下次还要试。手动"重新解析"时会先清掉这首歌的记忆。

### 导入后直接能听（自动补 ID）

洛雪脚本要的是平台内部 ID，普通曲库歌没有。所以解析前会先做一次自动匹配：

```
song 没有 musicInfo
  → 用「歌名 + 歌手」问音源自己的 search
  → 按标题（完全一致 80 / 包含 50）+ 歌手（30）+ 时长（±3s 15 / ±8s 8）打分
  → 取 ≥60 分里最高的一条，把它的 musicInfo 绑到这首歌
  → 缓存到 soda.lxMatch.v1，下次直接复用
```

于是「首页那 6 首演示歌」在导入音源后点开就能唱真实音频，不用去调试台手填 ID。

**音源没有 `search` 怎么办**：直接自己调平台搜索接口补 ID——网易云、QQ、酷狗的公开搜索都能用。

```
音源没有 search（大多数洛雪源都是这样）
  → 看它声明了哪些 musicUrl 平台（wy / tx / kg …）
  → 按平台调公开搜索接口，拿 songmid / hash / media_mid
  → 按歌名（80/45）+ 歌手（30）+ 时长（±3s 15 / ±8s 8）打分，≥50 分才算
  → 拼成洛雪脚本要的 musicInfo 塞进去
```

三个接口都不需要登录：

| 平台 | 接口 |
|---|---|
| 网易 | `music.163.com/api/search/get/web` |
| QQ | `c.y.qq.com/soso/fcgi-bin/client_search_cp` |
| 酷狗 | `mobilecdn.kugou.com/api/v3/search/song` |

所以像「椰子音源」这种只声明 `musicUrl` 的聚合源，现在也能放首页那 6 首歌了。

### 所有插件同时启用

MusicFree 插件不再是"选一个用"：

- `MusicFreeEngine.searchAll` 并行问**所有启用**的插件，按「歌名 + 歌手」去重
- 结果每条带插件名标签，点哪条就用哪个插件解析（每条结果自己记着 pluginID）
- 插件页的胶囊从"单选"变成"多选筛选"，默认全选；点「全部」一键恢复

首页 / 发现页搜索同理：本地结果 + 所有插件的结果一起出来，不用先挑插件。

### 平台搜歌（最直接的一条路）

搜索页顶部多了个「平台搜歌」入口：它不碰音源，直接调网易 / QQ / 酷狗的公开搜索接口，
拿到 `songmid` / `hash` 之后拼成 `musicInfo` 交给当前音源要直链。

```
搜「晴天」
  → 网易云 / QQ / 酷狗 三个接口并行
  → 结果按平台分组列出（网易 8 条、QQ 8 条、酷狗 8 条）
  → 点一条：musicInfo → 音源 musicUrl → 直链探测 → 播
```

这条路**不依赖音源是否声明 search**，所以任何只声明 `musicUrl` 的洛雪源都能用。

### 源内搜歌

音源管理里，支持 search 的源多了个「搜歌」按钮：输入歌名 → 结果列表 → 点一条直接播。
这条路径自带 `musicInfo`，不需要匹配，是"导入后马上能听"最短的一条路。

### 测速

音源管理页右上角「测速」：对每个启用的脚本各问一次真实直链，把毫秒数记下来，
卡片上直接显示（`< 800ms` 绿、更慢是黄）。测速结果同时决定解析顺序。

设置里新增「过滤试听片段」开关，默认开；关掉就按音源返回的原样播。

---

## 十四、版本号与发版

### 两套号，别混

| 键 | 长什么样 | 谁看 | 什么时候动 |
|---|---|---|---|
| `CFBundleShortVersionString`（`MARKETING_VERSION`） | `0.1.0` | 用户、App Store 页面 | 每次发版 |
| `CFBundleVersion`（`CURRENT_PROJECT_VERSION`） | `127` | 只有 Apple 和测试工具看 | 每次上传都必须是新号 |

规则：**同一个版本号下构建号必须递增**，否则 App Store Connect 直接拒收。重传同一个包也得 +1。

### 版本号怎么排

`主.次.修`，够用就好：

- **修**（0.1.1）：修 bug、调文案、换图标，不改功能面
- **次**（0.2.0）：加功能，向后兼容
- **主**（1.0.0）：面向真实用户发布，或者改了数据结构需要迁移

0.x 阶段可以随便发，「能装上、能用」就算数；到 1.0 才开始讲兼容性。

### 只改一个地方

```js
// tools/gen-xcodeproj.mjs 第 24 行
const MARKETING_VERSION = "0.1.0";
const CURRENT_PROJECT_VERSION = "1";
```

改完 `node tools/gen-xcodeproj.mjs`，四个 build config（App 的 Debug/Release + Widget 的 Debug/Release）一起生效。

**构建号不用手改**——`tools/build-ipa.sh` 会自动算：

```bash
BUILD_NUMBER   # 环境变量优先
     ↓ 没有的话
git rev-list --count HEAD   # 仓库里的提交数，天然递增
     ↓ 不在 git 仓库里
date +%Y%m%d%H             # 时间戳兜底
```

Codemagic 每次都从 git 拉，所以构建号就是提交数，永远不会重复。

### git tag 与 Release

tag 用 `v` 前缀，和 `MARKETING_VERSION` 一一对应：

```bash
git tag -a v0.1.0 -m "首个可用版本"
git push origin v0.1.0

# 或者用 gh 一步到位（打 tag + 建 Release + 附 ipa）
gh release create v0.1.0 build/SodaMusic.ipa \
  --title "v0.1.0 · 首个可用版本" \
  --notes-file <(sed -n '/## \[0.1.0\]/,$p' CHANGELOG.md)
```

### 更新日志

`CHANGELOG.md` 跟 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 走，
分 `新增 / 变更 / 修复 / 移除`，最新版本在最上面，未发布的写进「未发布」小节。

**发版时三件事一起做**：改 `MARKETING_VERSION` → 在 `CHANGELOG.md` 顶部记一笔 → 打 tag。

---

## 十五、接入 Codemagic 云端构建

仓库根目录已经有 `codemagic.yaml`，两个工作流：

| 工作流 | 需要什么 | 产出 |
|---|---|---|
| `ios-unsigned` | 什么都不用配 | 未签名 ipa（给 Sideloadly / AltStore 重签） |
| `ios-signed` | App Store Connect API Key + Team ID | 签名 ipa，可选直推 TestFlight |

### 接仓库（一次性，在网页上点）

1. 打开 [codemagic.io](https://codemagic.io)，用 GitHub 账号登录
2. **Add application** → 选 GitHub → 授权 → 选 `fushulun/Soda`
3. 项目类型选 **Other**（因为仓库里已经有 `codemagic.yaml`，不用它猜）
4. 进 **Settings → Build configuration**，确认 "Use codemagic.yaml" 是开的

个人账号每月 500 分钟免费额度，`mac_mini_m2` 一次构建大约 5–8 分钟。

### 为什么 ipa 不在 GitHub Actions 上出

GitHub 的 Linux runner 没有 Xcode，跑不了 `xcodebuild`；`macos-14` runner 需要账号能使用
macOS 配额（免费额度里通常要先开通账单/额度）。这个项目实测过：

```
runs-on: macos-14  →  启动 1 秒后 cancelled，0 个步骤
```

`.github/workflows/ios-build.yml` 是给"以后能用 macOS runner"准备的：
macOS 配额可用了，或者挂一台自托管 Mac runner，它就会直接产出 ipa 并挂到 Release。
**当前出包请走下面的 Codemagic。**

### 先跑未签名

选 `ios-unsigned` → **Start new build** → 分支 `main`。

它干的事和本地一样：生成工程 → 两个自检 → `tools/build-ipa.sh --unsigned`。
产物在构建页 **Artifacts** 里下载 `SodaMusic.ipa`。

### 再配签名（要装到真机才需要）

**① 拿 API Key**：App Store Connect → Users and Access → Integrations → App Store Connect API →
生成一个 **App Manager** 权限的 Key，记下 Issuer ID 和 Key ID，下载 `.p8`（只能下一次）。

**② 在 Codemagic 里建集成**：Team settings → **Integrations** → Developer Portal →
App Store Connect 选 **API key** 方式填入 → 集成名写 **`SodaAppStoreKey`**（要和 yaml 里一致）。

**③ 加环境变量**：应用 Settings → Environment variables → `TEAM_ID` = 你的 10 位团队 ID，
勾上 secure。

**④ 跑 `ios-signed`**。

签名是自动的：`build-ipa.sh` 检测到 Codemagic 注入的
`APP_STORE_CONNECT_KEY_PATH / _KEY_IDENTIFIER / _ISSUER_ID` 三个变量后，
会给 `xcodebuild` 带上 `-authenticationKeyPath` 等参数，
连 Widget 扩展的 App ID 和描述文件都由 Xcode 自己创建，不用手动去开发者后台点。

### 命令行触发（不用点网页）

```bash
export CM_API_TOKEN=...   # Codemagic → Teams → Integrations → API token
export CM_APP_ID=...      # 应用设置页 URL 里那段

./tools/trigger-codemagic.sh              # 跑 ios-unsigned
./tools/trigger-codemagic.sh ios-signed   # 跑签名工作流
./tools/trigger-codemagic.sh --status <buildId>
```

脚本会打印 build id 和进度页地址，适合塞进自己的发布脚本里。

### 常见坑

- **yaml 位置**：必须在仓库根目录（和 `README.md` 同级），放进子目录 Codemagic 找不到
- **集成名打错**：`integrations.app_store_connect` 的值是**你自己起的名字**，不是 Apple 的
- **TEAM_ID 没填**：`build-ipa.sh` 第一行 `: "${TEAM_ID:?...}"` 会直接报错退出，这是故意的
- **免费额度**：未签名构建不消耗 Apple 账号额度，但会消耗 Codemagic 分钟数

---

## 十六、还没做的（想做随时说）

**音源协议侧**

- `utils.crypto.rsaEncrypt`（现在只补了 md5/sha1/aes）
- `getMusicSheetInfo` / 榜单类 action（LX 侧还没接）

**账号**

- 掉线时自动重登（现在是提示 + 手动重登）

**播放体验**

- 歌词面板「翻译 / 音译」两行同时显示（现在只有一行翻译）
- 音源管理页加"源内搜索"入口（现在只在调试台里有）

**明确不做的**（2026-12 决定，别再加回来）

- `cheerio` / `big-integer` / RSA 注入 —— 覆盖的那几个插件收益太低
- 频谱通量起音检测 —— 能量包络够用
- 下载记录跨端同步 —— 需要服务端，不做
