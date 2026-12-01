import SwiftUI
import WebKit

@main
struct WinnowApp: App {
    var body: some Scene {
        WindowGroup {
            BrowserScreen()
        }
    }
}

/// One window with Instagram. Each window has its own web view; the login is shared.
struct BrowserScreen: View {
    @State private var browser = BrowserController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color(uiColor: browser.pageBackground).ignoresSafeArea()
            // Instagram's web page does not leave room for the status bar (Safari does that), so
            // the page starts below it. At the bottom, Instagram already adds room for the home bar.
            // The keyboard still shrinks the web view: the page then lays out above it, so a message
            // box at the bottom sits on the keyboard. Without that, WebKit kept the page as tall as
            // the screen and scrolled all of it up, and the box ended up partly under the keyboard.
            WebViewHost(webView: browser.webView, onReady: browser.start)
                .ignoresSafeArea(.container, edges: .bottom)
            if browser.isLoadingFirstPage {
                ProgressView()
                    .controlSize(.large)
            }
            if let message = browser.loadError {
                LoadErrorView(message: message, retry: browser.retry)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                browser.appBecameActive()
            } else if phase == .background {
                SeenStore.shared.flush()
            }
        }
    }
}

private struct LoadErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Instagram did not load", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try again", action: retry)
                .buttonStyle(.borderedProminent)
        }
        .background(Color(uiColor: .systemBackground))
    }
}

private struct WebViewHost: UIViewRepresentable {
    let webView: PageWebView
    /// Called once the web view is on screen at its real size.
    let onReady: () -> Void

    func makeUIView(context: Context) -> PageWebView {
        webView.onReady = onReady
        return webView
    }

    func updateUIView(_ uiView: PageWebView, context: Context) {}
}
