# 参与贡献

先说明这个项目是什么：一个 SwiftUI 练手的 iOS 播放器，UI 参考汽水音乐，
**不附带任何音源脚本**，音频来源需要自己导入（见 README「在线导入 + 内置示例源」）。

欢迎提 PR，尤其欢迎这些方向：

- 播放器/歌词相关的体验打磨
- 新音源协议适配（洛雪 LX、MusicFree 之外的）
- 性能与内存问题
- 文档纠错

## 环境

| 要做什么 | 需要什么 |
|---|---|
| 跑起来 / 出包 | macOS + Xcode 15+ |
| 只改代码 / 文档 | 任何系统都行（Windows 上没法编译，但可以改 + 跑自检） |

最低 iOS 17.0，Swift 5，**零第三方依赖**——这条别破坏，不要引入 SPM/CocoaPods。

## 改完必须跑的三条命令

```bash
node tools/gen-xcodeproj.mjs    # 增删 Swift 文件后一定要跑
node tools/check-pbxproj.mjs    # 工程结构
node tools/check-project.mjs    # 源码体检
```

CI 会跑同样三步，并且会检查 **生成出来的 pbxproj 与提交的一致**——
所以如果你手改了 `project.pbxproj`，CI 会红。正确做法是改生成器，再重新生成。

### 两条硬规则

**1. 不要手改 `SodaMusic.xcodeproj/project.pbxproj`**

它是 `tools/gen-xcodeproj.mjs` 生成的（对象 ID 用 `sha1(kind:path)` 前 24 位，稳定可复现）。
加文件、加资源、加 target、加构建配置，都是去改生成器。

**2. 不要提交这些**

`build/`、`DerivedData/`、`xcuserdata/`、`*.ipa`、`*.zip`、`tools/_*.js`（探针下载的临时音源）。
`.gitignore` 已经覆盖，别用 `git add -f` 绕过去。

## 代码风格

- 注释写中文，人能看懂就行，不要堆装饰性注释
- 新增的 View / 存储都放对应目录：`Audio/` 放播放与数据，`Services/` 放协议运行时，`Views/` 放界面
- 视图里不放业务逻辑，状态都进 `@MainActor` 的 Store / Manager
- 持久化统一 UserDefaults + JSON（体量小，不上 CoreData），参考 `LibraryStorage.swift`

## 提交信息

`类型: 一句话说明`，类型用 `feat` / `fix` / `refactor` / `docs` / `chore`。

```
feat: 支持歌单批量加入队列
fix: AutoMix 淡入完成时误暂停新播放器
docs: 补充 cache 上限的淘汰规则
```

一个 commit 只做一件事，别把「加功能 + 顺手重构三个文件」混在一起。

## PR 清单

提 PR 前自己过一遍：

- [ ] 三条自检命令都通过
- [ ] 本地 `⌘R` 跑过，受影响的界面手动点过一遍
- [ ] 没有提交音源脚本、cookie、token、个人路径
- [ ] 改了界面的话，附一张截图或说明影响哪几屏
- [ ] 改了 README 声称的行为时，README 同步更新

## 关于音源

仓库里只有 `examples/demo-source.js` 和打包用的副本，那是自己写的示例。
**不要把第三方音源脚本提交进来**——版权归各自作者，也会给仓库带来不必要的麻烦。
需要测的话用 `tools/probe-*.mjs` 在本地跑。
