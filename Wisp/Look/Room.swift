import UIKit

/// The space there is to work with. Most phones leave the same room on both sides. iPhone Duo keeps its clock and camera
/// in a column down one side, so everything you touch stays out of that column, and the buttons move into the foot of it.
struct Room: Equatable {
    var full: CGSize
    var safe: UIEdgeInsets

    /// How wide the column is, or nothing on phones without one.
    var column: CGFloat { abs(safe.right - safe.left) > 40 ? max(safe.left, safe.right) : 0 }
    var sided: Bool { column > 0 }
    var trailing: Bool { safe.right >= safe.left }
    var left: CGFloat { sided && !trailing ? column : 0 }
    var right: CGFloat { sided && trailing ? column : 0 }
    /// Everything beside the column.
    var area: CGRect { CGRect(x: left, y: 0, width: max(full.width - left - right, 1), height: full.height) }
    var mid: CGFloat { area.midX }
    /// A phone lying on its side has no height to spare.
    var low: Bool { full.width > full.height && full.height < 520 }
    /// Open like a book: two halves, with nothing lying across the fold.
    var broad: Bool { full.width > full.height && !low }
    /// The middle of the half Marvin has to himself.
    var half: CGFloat { (left + full.width / 2) / 2 }

    /// The window, whatever size it is. The screen is only a guess for the moment before there is one.
    @MainActor static var window: CGRect { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.bounds ?? UIScreen.main.bounds }
}
