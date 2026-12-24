import SwiftUI
import WebKit

/// Puts the current tab's web view on screen. Swapping tabs swaps the view; nothing reloads.
struct PageHost: UIViewControllerRepresentable {
    let web: WKWebView?
    func makeUIViewController(context: Context) -> Holder { Holder() }
    func updateUIViewController(_ holder: Holder, context: Context) { holder.show(web) }

    final class Holder: UIViewController {
        private weak var shown: WKWebView?

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            // Keeps a site's own bottom buttons above Tern's bar.
            additionalSafeAreaInsets.bottom = 40
        }

        func show(_ web: WKWebView?) {
            guard web !== shown || web?.superview !== view else { return }
            if let shown, shown !== web, shown.superview === view { shown.removeFromSuperview() }
            shown = web
            guard let web else { return }
            web.frame = view.bounds
            web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(web)
        }
    }
}
