//
//  SodaMusicWidget.swift
//  灵动岛 + 锁屏实时活动
//
//  这里只做展示：进度条用 ProgressView(timerInterval:) 自己走，
//  所以 App 那边只在换歌 / 暂停时推一次，不用按秒刷新。
//

import WidgetKit
import SwiftUI
import ActivityKit

@main
struct SodaMusicWidgetBundle: WidgetBundle {
    var body: some Widget {
        PlaybackLiveActivity()
    }
}

struct PlaybackLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PlaybackActivityAttributes.self) { context in
            LockScreenCard(context: context)
                .activityBackgroundTint(LiveColor.hex(0x0B0B0D))
                .activitySystemActionForegroundColor(LiveColor.accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Cover(symbol: context.state.symbol,
                          hex: context.state.coverHex,
                          size: 46)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.isPlaying ? "播放中" : "已暂停")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(context.state.isPlaying ? LiveColor.accent : .secondary)
                        Text(timeText(context))
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(context.state.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(context.state.artist)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    Progress(context: context)
                }
            } compactLeading: {
                Image(systemName: "waveform")
                    .foregroundStyle(LiveColor.accent)
            } compactTrailing: {
                Image(systemName: context.state.isPlaying ? "pause.fill" : "play.fill")
                    .foregroundStyle(LiveColor.accent)
            } minimal: {
                Image(systemName: "music.note")
                    .foregroundStyle(LiveColor.accent)
            }
            .keylineTint(LiveColor.accent)
        }
    }

    private func timeText(_ context: ActivityViewContext<PlaybackActivityAttributes>) -> String {
        let elapsed = max(0, Date().timeIntervalSince(context.state.startedAt))
        let duration = max(1, context.state.duration)
        let current = min(duration, elapsed)
        return "\(mmss(current)) / \(mmss(duration))"
    }

    private func mmss(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

// MARK: - 锁屏卡片

struct LockScreenCard: View {
    let context: ActivityViewContext<PlaybackActivityAttributes>

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Cover(symbol: context.state.symbol, hex: context.state.coverHex, size: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text(context.state.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(context.state.artist)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Image(systemName: context.state.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(LiveColor.accent)
            }

            Progress(context: context)

            HStack {
                Text(timeText)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                Text("汽水音乐")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
        .padding(14)
    }

    private var timeText: String {
        let elapsed = max(0, Date().timeIntervalSince(context.state.startedAt))
        let duration = max(1, context.state.duration)
        func mmss(_ seconds: Double) -> String {
            let total = Int(seconds.rounded())
            return String(format: "%02d:%02d", total / 60, total % 60)
        }
        return "\(mmss(min(duration, elapsed))) / \(mmss(duration))"
    }
}

// MARK: - 小组件

struct Progress: View {
    let context: ActivityViewContext<PlaybackActivityAttributes>

    var body: some View {
        let duration = max(1, context.state.duration)
        let end = context.state.startedAt.addingTimeInterval(duration)

        ProgressView(timerInterval: context.state.startedAt...end, countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(LiveColor.accent)
    }
}

struct Cover: View {
    let symbol: String
    let hex: UInt32
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(LinearGradient(colors: [LiveColor.hex(hex), LiveColor.hex(hex, alpha: 0.45)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol.isEmpty ? "music.note" : symbol)
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            )
    }
}
