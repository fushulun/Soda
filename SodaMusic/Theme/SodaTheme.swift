//
//  SodaTheme.swift
//  汽水音乐风 · 设计系统
//  统一的色板 / 字体 / 圆角 / 动效曲线，全部 UI 只从这里取色。
//

import SwiftUI
import UIKit

// MARK: - 色板

enum Soda {
    // MARK: 舞台
    // 首页 / 全屏播放页永远是深色：封面、歌词、极光都要那个对比度。
    // 主题切换只影响「浏览/我的」这些外框页面。
    static let stageDark    = Color(hex: 0x08080A)
    static let stageFade    = Color.black
    /// 压在渐变/封面上的文字——任何主题下都是白
    static let onArt        = Color.white

    // MARK: 主题色（跟着外观走）
    static let bg           = Color.adaptive(dark: 0x08080A, light: 0xF4F5F7)
    static let bgElevated   = Color.adaptive(dark: 0x121317, light: 0xFFFFFF)
    static let surface      = Color.adaptive(dark: 0x1A1C21, light: 0xFFFFFF)
    static let surfaceHi    = Color.adaptive(dark: 0x262931, light: 0xECEEF2)

    // 文字
    static let textPrimary  = Color.adaptive(dark: 0xFFFFFF, light: 0x0B0C10)
    static let textSecond   = Color.adaptiveAlpha(dark: (0xFFFFFF, 0.60), light: (0x0B0C10, 0.58))
    static let textTertiary = Color.adaptiveAlpha(dark: (0xFFFFFF, 0.34), light: (0x0B0C10, 0.34))

    // 品牌色：汽水绿
    static let accent       = Color(hex: 0x3BE87B)
    static let accentDim    = Color(hex: 0x2BC463)
    static let accentWash   = Color(hex: 0x3BE87B).opacity(0.16)

    // 功能色
    static let like         = Color(hex: 0xFF4D6D)
    static let star         = Color(hex: 0xFFC94D)
    static let info         = Color(hex: 0x4DA3FF)

    static let divider      = Color.adaptiveAlpha(dark: (0xFFFFFF, 0.08), light: (0x0B0C10, 0.08))
    static let hairline     = Color.adaptiveAlpha(dark: (0xFFFFFF, 0.14), light: (0x0B0C10, 0.12))

    /// 通用前景色（深色模式白 / 浅色模式近黑），自带透明度
    static func ink(_ alpha: Double) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(white: 1.0, alpha: alpha)
                : UIColor(white: 0.04, alpha: alpha)
        })
    }

    // 通用渐变
    static let brandGradient = LinearGradient(
        colors: [Color(hex: 0x3BE87B), Color(hex: 0x1FC9C9)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let fadeBottom = LinearGradient(
        colors: [.clear, Color.black.opacity(0.55), Color.black.opacity(0.88)],
        startPoint: .top,
        endPoint: .bottom
    )

    static let fadeTop = LinearGradient(
        colors: [Color.black.opacity(0.62), .clear],
        startPoint: .top,
        endPoint: .bottom
    )

    // 圆角
    enum Radius {
        static let chip: CGFloat = 14
        static let card: CGFloat = 20
        static let cover: CGFloat = 26
        static let sheet: CGFloat = 28
    }
}

// MARK: - 字体

extension Font {
    /// 全站字体入口。rounded 设计让深色界面显得更"活泼"，接近汽水的调性。
    static func soda(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static let sodaTitle   = Font.soda(26, .bold)
    static let sodaHead    = Font.soda(19, .semibold)
    static let sodaBody    = Font.soda(15, .regular)
    static let sodaCaption = Font.soda(12, .medium)
    static let sodaMicro   = Font.soda(10.5, .semibold)
}

// MARK: - Color Hex

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

// MARK: - 常用修饰器

extension View {
    /// 毛玻璃胶囊（tab bar / mini player 用）
    func glassPill(corner: CGFloat = 22) -> some View {
        self
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Soda.ink(0.10), lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    /// 带描边的深色卡片
    func sodaCard(radius: CGFloat = Soda.Radius.card) -> some View {
        self
            .background(Soda.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Soda.hairline.opacity(0.5), lineWidth: 0.6)
            )
    }

    /// 点一下轻微回弹
    func pressable() -> some View { modifier(PressableStyle()) }
}

private struct PressableStyle: ViewModifier {
    func body(content: Content) -> some View {
        content.buttonStyle(BounceButtonStyle())
    }
}

struct BounceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - 数字格式化

enum TimeFmt {
    static func mmss(_ t: TimeInterval) -> String {
        guard t.isFinite, t >= 0 else { return "00:00" }
        let total = Int(t.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    /// 刚刚 / 12 分钟前 / 昨天 / 4 月 8 日
    static func relative(_ timestamp: TimeInterval) -> String {
        guard timestamp > 0 else { return "很久以前" }
        let seconds = Date().timeIntervalSince1970 - timestamp
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前" }
        if seconds < 86_400 { return "\(Int(seconds / 3600)) 小时前" }
        if seconds < 172_800 { return "昨天" }
        let formatter = DateFormatter()
        formatter.dateFormat = "M 月 d 日"
        return formatter.string(from: Date(timeIntervalSince1970: timestamp))
    }

    /// 12.3w / 3.4k / 892
    static func count(_ n: Int) -> String {
        switch n {
        case ..<1000:            return "\(n)"
        case ..<10_000:          return String(format: "%.1fk", Double(n) / 1000)
        case ..<100_000_000:     return String(format: "%.1fw", Double(n) / 10_000)
        default:                 return String(format: "%.1f亿", Double(n) / 100_000_000)
        }
    }
}


// MARK: - 动态色

extension Color {
    static func adaptive(dark: UInt32, light: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }

    static func adaptiveAlpha(dark: (UInt32, Double), light: (UInt32, Double)) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(hex: dark.0, alpha: dark.1)
                : UIColor(hex: light.0, alpha: light.1)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: CGFloat(alpha))
    }
}

// MARK: - 外观

enum AppearanceMode: String, CaseIterable, Identifiable {
    case dark, light, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark:   return "深色"
        case .light:  return "浅色"
        case .system: return "跟随系统"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark:   return .dark
        case .light:  return .light
        case .system: return nil
        }
    }

    var next: AppearanceMode {
        switch self {
        case .dark:   return .light
        case .light:  return .system
        case .system: return .dark
        }
    }
}
