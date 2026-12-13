//
//  QishuiVerificationView.swift
//  Soda · 承载汽水官方安全验证组件
//
//  页面本身来自汽水官方域名，原生只提供容器和取消按钮，
//  不读取、不改写验证过程中的任何凭证。
//

import SwiftUI
import WebKit

struct QishuiVerificationView: View {
    let webView: WKWebView
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("汽水音乐安全验证")
                    .font(.soda(18, .bold))
                    .foregroundStyle(Soda.textPrimary)
                Spacer()
                Button("取消") { onCancel() }
                    .font(.soda(12.5, .semibold))
                    .foregroundStyle(Soda.textSecond)
            }

            QishuiVerificationBrowser(webView: webView)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text("请在页面内完成官方验证，完成后会自动继续扫码登录。")
                .font(.soda(11))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .background(Soda.bgElevated.ignoresSafeArea())
    }
}

private struct QishuiVerificationBrowser: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
