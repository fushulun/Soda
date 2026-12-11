//
//  EffectsSheet.swift
//  音效面板：开关 + 预设 + 五段增益
//

import SwiftUI

struct EffectsSheet: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var effects = AudioEffectsManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    presetRow
                    bands
                    note
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
        }
        .background(Soda.bgElevated.ignoresSafeArea())
    }

    // MARK: 头部

    private var header: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("音效")
                        .font(.soda(16, .bold))
                        .foregroundStyle(Soda.textPrimary)
                    Text(effects.enabled ? "\(effects.preset.name) · 已启用" : "5 段均衡器 · 未启用")
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { effects.enabled },
                    set: { effects.setEnabled($0) }
                ))
                .labelsHidden()
                .tint(Soda.accent)

                Button { dismiss() } label: {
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

    // MARK: 预设

    private var presetRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("预设")
                .font(.soda(11.5, .semibold))
                .foregroundStyle(Soda.textTertiary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(EQPreset.allCases) { item in
                        Button {
                            effects.select(item)
                        } label: {
                            Text(item.name)
                                .font(.soda(12.5, .semibold))
                                .foregroundStyle(effects.preset == item ? .black : Soda.textSecond)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(effects.preset == item ? Soda.accent : Soda.ink(0.06)))
                        }
                        .buttonStyle(BounceButtonStyle())
                    }
                }
                .padding(.horizontal, 1)
            }
        }
    }

    // MARK: 频段

    private var bands: some View {
        VStack(spacing: 10) {
            ForEach(Array(EQBandLabels.enumerated()), id: \.offset) { index, label in
                bandRow(index: index, label: label)
            }
        }
        .padding(14)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .opacity(effects.enabled ? 1 : 0.45)
        .allowsHitTesting(effects.enabled)
    }

    private func bandRow(index: Int, label: String) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Soda.textTertiary)
                .frame(width: 34, alignment: .leading)

            Slider(
                value: Binding(
                    get: { effects.gains.indices.contains(index) ? effects.gains[index] : 0 },
                    set: { effects.setGain($0, at: index) }
                ),
                in: -12...12,
                step: 0.5
            )
            .tint(Soda.accent)

            Text(String(format: "%+.1f", effects.gains.indices.contains(index) ? effects.gains[index] : 0))
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(abs(effects.gains.indices.contains(index) ? effects.gains[index] : 0) < 0.05
                                 ? Soda.textTertiary.opacity(0.6) : Soda.accent)
                .frame(width: 38, alignment: .trailing)
        }
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("调增益、换预设是实时生效的；只有打开 / 关闭音效会重建一次播放项（进度保留）。")
                .font(.soda(10.5))
                .foregroundStyle(Soda.textTertiary)
                .lineSpacing(3)

            Button {
                effects.reset()
                player.show(toast: "音效已重置")
            } label: {
                Text("重置全部")
                    .font(.soda(12, .semibold))
                    .foregroundStyle(effects.isNeutral ? Soda.textTertiary : Soda.like)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Soda.ink(0.06)))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(effects.isNeutral && !effects.enabled)
        }
    }
}
