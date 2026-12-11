//
//  SodaComponents.swift
//  可复用原子组件：封面、极光背景、进度条、右侧互动栏、滚动标题……
//

import SwiftUI

// MARK: - 封面（渐变兜底 + 真实专辑图）

struct CoverArt: View {
    let song: Song
    var size: CGFloat
    var corner: CGFloat = Soda.Radius.cover
    var showSymbol: Bool = true

    @State private var imageLoaded = false

    var body: some View {
        ZStack {
            // ① 底色渐变：永远在第一层，图片没下来之前先顶着
            LinearGradient(colors: song.cover,
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)

            // ② 两团光斑制造"封面材质感"（只在没有真实图时出现）
            if !imageLoaded {
                Circle()
                    .fill(.white.opacity(0.22))
                    .frame(width: size * 0.62)
                    .blur(radius: size * 0.13)
                    .offset(x: -size * 0.20, y: -size * 0.24)
                Circle()
                    .fill(.black.opacity(0.22))
                    .frame(width: size * 0.52)
                    .blur(radius: size * 0.11)
                    .offset(x: size * 0.22, y: size * 0.26)
            }

            // ③ 真实专辑图
            if let url = song.coverURL {
                AsyncImage(url: url,
                           transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .onAppear { imageLoaded = true }
                    case .failure:
                        Color.clear.onAppear { imageLoaded = false }
                    default:
                        // 加载中：保持渐变 + 符号，不出现空白闪烁
                        Color.clear
                    }
                }
            }

            // ④ 没有真实图时用符号当"封面"
            if showSymbol && !imageLoaded {
                Image(systemName: song.symbol)
                    .font(.system(size: size * 0.28, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
            }

            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .onChange(of: song.id) { _, _ in imageLoaded = false }
    }
}

// MARK: - 歌单 / 专辑封面

struct PlaylistArt: View {
    let colors: [Color]
    var symbol: String
    var size: CGFloat
    var corner: CGFloat = 18
    var playCount: Int? = nil

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)

            Circle()
                .fill(.white.opacity(0.20))
                .frame(width: size * 0.55)
                .blur(radius: size * 0.16)
                .offset(x: -size * 0.26, y: -size * 0.28)

            Image(systemName: symbol)
                .font(.system(size: size * 0.30, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)

            if let count = playCount {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        HStack(spacing: 3) {
                            Image(systemName: "play.fill").font(.system(size: 8, weight: .bold))
                            Text(TimeFmt.count(count)).font(.soda(10, .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(.black.opacity(0.35)))
                        .padding(size * 0.05)
                    }
                }
            }

            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.8)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

// MARK: - 极光氛围背景

struct AuroraBackground: View {
    let colors: [Color]

    private var c0: Color { colors.first ?? Soda.accent }
    private var c1: Color { colors.count > 1 ? colors[1] : c0 }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Soda.stageDark

                Circle()
                    .fill(c0)
                    .frame(width: geo.size.width * 1.15)
                    .blur(radius: 140)
                    .offset(x: -geo.size.width * 0.22, y: -geo.size.height * 0.26)
                    .opacity(0.55)

                Circle()
                    .fill(c1)
                    .frame(width: geo.size.width * 0.95)
                    .blur(radius: 150)
                    .offset(x: geo.size.width * 0.32, y: geo.size.height * 0.30)
                    .opacity(0.45)

                Circle()
                    .fill(.black)
                    .frame(width: geo.size.width * 1.4)
                    .blur(radius: 90)
                    .offset(y: geo.size.height * 0.55)
                    .opacity(0.6)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .background(Soda.bg.ignoresSafeArea())
    }
}

// MARK: - 进度条（可拖动）

struct SodaProgressBar: View {
    var progress: Double
    var height: CGFloat = 3
    var interactive: Bool = true
    var onSeek: ((Double) -> Void)?

    @State private var dragging = false
    @State private var dragValue: Double = 0

    private var shown: Double { dragging ? dragValue : min(1, max(0, progress)) }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .frame(height: height)

                Capsule()
                    .fill(LinearGradient(colors: [Soda.accent, Color(hex: 0x1FC9C9)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, w * shown), height: height)

                Circle()
                    .fill(.white)
                    .frame(width: dragging ? 13 : 9)
                    .shadow(color: Soda.accent.opacity(0.6), radius: dragging ? 8 : 0)
                    .offset(x: min(w - (dragging ? 13 : 9), max(0, w * shown - (dragging ? 6.5 : 4.5))))
                    .opacity(interactive ? 1 : 0)
            }
            .frame(height: 22, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        guard interactive else { return }
                        dragging = true
                        dragValue = min(1, max(0, v.location.x / w))
                    }
                    .onEnded { _ in
                        guard interactive else { return }
                        onSeek?(dragValue)
                        dragging = false
                    }
            )
            .animation(.easeOut(duration: 0.15), value: dragging)
        }
        .frame(height: 22)
    }
}

// MARK: - 玻璃圆按钮

struct GlassCircleButton: View {
    let icon: String
    var size: CGFloat = 36
    var tint: Color = Soda.textPrimary
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(.ultraThinMaterial))
                .overlay(Circle().strokeBorder(Soda.ink(0.12), lineWidth: 0.7))
        }
        .buttonStyle(BounceButtonStyle())
    }
}

// MARK: - 右侧竖向互动栏（抖音/汽水 的标志性结构）

struct RailButton: View {
    let icon: String
    var activeIcon: String? = nil
    var active: Bool = false
    var count: Int? = nil
    var tint: Color = .white
    var label: String? = nil
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 4) {
            Button(action: action) {
                Image(systemName: active ? (activeIcon ?? icon) : icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(active ? tint : .white)
                    .symbolEffect(.bounce, value: active)
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
                    .frame(width: 46, height: 34)
            }
            .buttonStyle(BounceButtonStyle())

            if let c = count {
                Text(TimeFmt.count(c))
                    .font(.soda(11, .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .contentTransition(.numericText())
                    .shadow(color: .black.opacity(0.4), radius: 4)
            } else if let l = label {
                Text(l)
                    .font(.soda(11, .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
    }
}

// MARK: - 标签胶囊

struct TagPill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.soda(11, .semibold))
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(.white.opacity(0.15)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.10), lineWidth: 0.6))
    }
}

// MARK: - 滚动标题（长歌名自动跑马灯）

struct MarqueeText: View {
    let text: String
    var font: Font = .soda(14, .semibold)
    var color: Color = Soda.textPrimary
    var speed: Double = 30

    @State private var offset: CGFloat = 0
    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            Text(text)
                .font(font)
                .foregroundStyle(color)
                .lineLimit(1)
                .fixedSize()
                .offset(x: offset)
                .background(
                    GeometryReader { g in
                        Color.clear
                            .onAppear { textWidth = g.size.width; restart() }
                    }
                )
                .frame(width: geo.size.width, alignment: .leading)
                .onAppear { boxWidth = geo.size.width; restart() }
                .onChange(of: geo.size.width) { _, w in boxWidth = w; restart() }
        }
        .clipped()
    }

    private func restart() {
        offset = 0
        guard boxWidth > 0, textWidth > boxWidth else { return }
        let overflow = textWidth - boxWidth + 20
        let duration = Double(overflow) / speed
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) {
                offset = -overflow
            }
        }
    }
}

// MARK: - 播放中的小跳条

struct PlayingBars: View {
    var color: Color = Soda.accent
    var active: Bool = true
    var height: CGFloat = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !active)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: barHeight(index: i, time: t))
                }
            }
            .frame(height: height, alignment: .bottom)
        }
    }

    /// 拆出来是为了让编译器好推类型（写在 ViewBuilder 里会超时）
    private func barHeight(index: Int, time: TimeInterval) -> CGFloat {
        guard active else { return 3 }
        let speed = 2.4 + Double(index) * 0.42
        let phase = Double(index) * 1.3
        let wave = abs(sin(time * speed + phase))
        return 3 + (height - 3) * CGFloat(wave)
    }
}

// MARK: - 旋转修饰器（唱片）

struct SpinModifier: ViewModifier {
    var active: Bool
    @State private var angle: Double = 0

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(angle))
            .onAppear { if active { spin() } }
            .onChange(of: active) { _, a in
                if a { spin() } else { stop() }
            }
    }

    private func spin() {
        withAnimation(.linear(duration: 22).repeatForever(autoreverses: false)) {
            angle += 360
        }
    }

    private func stop() {
        withAnimation(.easeOut(duration: 0.5)) {
            angle = angle.truncatingRemainder(dividingBy: 360)
        }
    }
}

extension View {
    func spinning(_ active: Bool) -> some View { modifier(SpinModifier(active: active)) }
}

// MARK: - 分区标题

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = "全部"

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.soda(18, .bold)).foregroundStyle(Soda.textPrimary)
            if let s = subtitle {
                Text(s).font(.soda(12, .medium)).foregroundStyle(Soda.textTertiary)
            }
            Spacer()
            if let t = trailing {
                Text(t).font(.soda(13, .medium)).foregroundStyle(Soda.textSecond)
            }
        }
        .padding(.horizontal, 20)
    }
}

// MARK: - 头像（首字 + 配色）

struct AvatarCircle: View {
    let name: String
    var color: Color = Soda.accent
    var size: CGFloat = 44
    var ring: Bool = true

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.55)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Text(String(name.prefix(1)))
                .font(.soda(size * 0.42, .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            Circle().strokeBorder(.white.opacity(ring ? 0.85 : 0), lineWidth: 1.6)
        )
    }
}

// MARK: - 底部弹出层抓手

struct SheetGrabber: View {
    var body: some View {
        Capsule()
            .fill(Soda.ink(0.22))
            .frame(width: 38, height: 4.5)
            .padding(.top, 8)
            .padding(.bottom, 6)
    }
}
