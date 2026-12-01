import UIKit
import WebKit

// Repairs for a page that is not drawn when the app comes to the front.

extension BrowserController {
    /// Feedback from an iPad: after opening the app the screen stayed black until a rotation. It
    /// could not be reproduced on a simulator, so this repairs the likely causes when the app comes to
    /// the front: a scroll position past the end of the page, and a page laid out for another size
    /// (or not at all). A rotation fixed it, so the repair does what a rotation does: the web view
    /// changes size, and WebKit and Instagram lay the page out again.
    func checkPageIsDrawn() {
        // While a page loads, the content size can still be the new page's (small) one; moving the
        // scroll position then would put the feed at the top.
        let scrollView = webView.scrollView
        guard webView.window != nil, webView.bounds.width > 0, webView.url != nil, !webView.isLoading,
            scrollView.contentSize.height > 0
        else {
            return
        }
        let maxY = scrollView.maxOffsetY
        if scrollView.contentOffset.y > maxY + 1, !scrollView.isDragging, !scrollView.isDecelerating {
            log.notice("The page was scrolled past its end; moved back")
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: maxY), animated: false)
        }
        webView.evaluateJavaScript(
            "[window.innerWidth, document.body ? document.body.getBoundingClientRect().height : 0]", in: nil,
            in: .defaultClient
        ) { [weak self] result in
            guard let self, case .success(let value) = result, let numbers = value as? [NSNumber], numbers.count == 2
            else {
                return
            }
            let pageWidth = numbers[0].doubleValue * webView.scrollView.zoomScale
            let pageHeight = numbers[1].doubleValue
            if abs(pageWidth - webView.bounds.width) > 2 || pageHeight == 0 {
                let viewWidth = webView.bounds.width
                log.notice(
                    """
                    Page laid out for width \(pageWidth, privacy: .public) (view \(viewWidth, privacy: .public)), \
                    height \(pageHeight, privacy: .public); laying it out again
                    """)
                layOutPageAgain()
            }
        }
    }

    /// Changes the web view's size by half a point for a moment, like a (very small) rotation.
    private func layOutPageAgain() {
        let frame = webView.frame
        let nudged = frame.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: 0.5, right: 0))
        webView.frame = nudged
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            // SwiftUI owns the frame; put it back only if nothing else changed it meanwhile.
            if let self, webView.frame == nudged {
                webView.frame = frame
            }
        }
    }
}

extension UIScrollView {
    /// The furthest the content can scroll down.
    var maxOffsetY: CGFloat {
        let insets = adjustedContentInset
        return max(-insets.top, contentSize.height - bounds.height + insets.bottom)
    }
}

/// The main web view. It starts the first load only once it is in a window and has a size: a page
/// that loaded while the web view had no size yet could stay black on an iPad until a rotation.
/// SwiftUI hosts this view directly (not inside a container), so the keyboard still shrinks it.
final class PageWebView: WKWebView {
    /// Called once, at the first layout in a window with a size.
    var onReady: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        if window != nil, bounds.width > 0, bounds.height > 0, let ready = onReady {
            onReady = nil
            ready()
        }
    }
}
