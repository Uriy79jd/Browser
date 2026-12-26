import UIKit

/// For films only: a soft dot wherever a finger is.
extension UIWindow {
    static let dots: Void = {
        guard UserDefaults.standard.bool(forKey: "dots"), let a = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.sendEvent(_:))), let b = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.dotted(_:))) else { return }
        method_exchangeImplementations(a, b)
    }()
    @objc func dotted(_ e: UIEvent) {
        dotted(e)
        guard e.type == .touches else { return }
        for t in e.allTouches ?? [] where t.phase != .stationary {
            guard let s = windowScene, let top = s.windows.first(where: { $0.windowLevel == .normal }) else { continue }
            let p = t.location(in: top), d = CALayer(); d.frame = CGRect(x: p.x - 17, y: p.y - 17, width: 34, height: 34); d.cornerRadius = 17
            d.backgroundColor = UIColor(white: 0.55, alpha: 0.45).cgColor; d.borderColor = UIColor(white: 1, alpha: 0.9).cgColor; d.borderWidth = 2; d.zPosition = 1e6; top.layer.addSublayer(d)
            let f = CABasicAnimation(keyPath: "opacity"); f.fromValue = 1; f.toValue = 0; f.duration = t.phase == .moved ? 0.16 : 0.55; f.isRemovedOnCompletion = false; f.fillMode = .forwards; d.add(f, forKey: "f")
            DispatchQueue.main.asyncAfter(deadline: .now() + f.duration) { d.removeFromSuperlayer() }
        }
    }
}
