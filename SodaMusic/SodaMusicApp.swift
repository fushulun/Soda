//
//  SodaMusicApp.swift
//  汽水音乐风格播放器 · 入口
//

import SwiftUI

@main
struct SodaMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var player = AudioPlayerManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(player)
                .task {
                    // 锁屏 / 控制中心 / 线控接管
                    NowPlayingCenter.shared.bind(to: player)
                    // 灵动岛 / 锁屏实时活动
                    LiveActivityManager.shared.bind(to: player)
                    // 收听统计
                    ListeningStats.shared.bind(to: player)
                    // 外接设备检测（蓝牙/有线/AirPlay）
                    AudioRouteMonitor.shared.onExternalConnected = { label in
                        player.handleExternalAudioConnected(label)
                    }
                    AudioRouteMonitor.shared.start()
                }
        }
    }
}
