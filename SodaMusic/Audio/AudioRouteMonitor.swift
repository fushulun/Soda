//
//  AudioRouteMonitor.swift
//  外接音频输出检测：蓝牙耳机 / 音箱 / 有线 / AirPlay / 车机
//
//  只关心一件事：现在的声音是不是从"手机喇叭以外"出来的。
//  是的话，说明用户可能正对着音箱或车机，这时候自动把歌词亮出来比较合理。
//

import Foundation
import AVFAudio
import Combine

@MainActor
final class AudioRouteMonitor: ObservableObject {

    static let shared = AudioRouteMonitor()

    @Published private(set) var isExternal: Bool = false
    /// "AirPods Pro" / "蓝牙音箱" / "有线耳机" / "AirPlay" / nil
    @Published private(set) var routeLabel: String?

    /// 接通外接设备那一刻的回调（只在"从无到有"时触发）
    var onExternalConnected: ((String) -> Void)?

    private var observer: NSObjectProtocol?
    private var started = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true

        refresh()

        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleRouteChange() }
        }
    }

    private func handleRouteChange() {
        let wasExternal = isExternal
        refresh()

        if !wasExternal, isExternal, let label = routeLabel {
            onExternalConnected?(label)
        }
    }

    private func refresh() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let primary = outputs.first else {
            isExternal = false
            routeLabel = nil
            return
        }

        switch primary.portType {
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .airPlay, .carAudio, .usbAudio:
            isExternal = true
        case .headphones, .headsetMic:
            isExternal = true
        default:
            isExternal = false
        }

        routeLabel = isExternal ? Self.label(for: primary) : nil
    }

    private static func label(for port: AVAudioSessionPortDescription) -> String {
        if !port.portName.isEmpty { return port.portName }

        switch port.portType {
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE: return "蓝牙设备"
        case .headphones, .headsetMic:                   return "有线耳机"
        case .airPlay:                                    return "AirPlay"
        case .carAudio:                                   return "车载音频"
        case .usbAudio:                                   return "USB 音频"
        default:                                          return "外接设备"
        }
    }

    var symbolName: String {
        guard let label = routeLabel else { return "iphone" }
        if label.contains("AirPods") || label.contains("耳机") || label.contains("Headphone") {
            return "airpodspro"
        }
        return "hifispeaker.2"
    }
}
