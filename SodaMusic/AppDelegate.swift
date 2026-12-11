//
//  AppDelegate.swift
//  只做一件事：把后台下载会话的 completionHandler 接过来
//
//  App 被系统在后台拉起时，UIKit 会先调 handleEventsForBackgroundURLSession，
//  completionHandler 必须等会话把事件都派发完（urlSessionDidFinishEvents）再调，
//  否则系统会认为 App 没处理完，后续后台任务可能不被调度。
//

import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        // UIKit 保证这个回调在主线程
        MainActor.assumeIsolated {
            DownloadManager.shared.attachBackgroundCompletion(completionHandler)
        }
    }
}
