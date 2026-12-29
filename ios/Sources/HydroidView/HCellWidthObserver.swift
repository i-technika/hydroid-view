import UIKit

/// Lays out the cell it is in as soon as that has another width. A cell that sizes itself is asked
/// for its height before it is laid out, and an `HView` in it would still say the one for the width
/// it had. As of iOS 26 the cell is not always asked again when it tells that this was wrong.
///
/// It has no height and is hidden. UIKit gives it the width of the cell along with the cell itself.
final class HCellWidthObserver: UIView {
  private var lastWidth: CGFloat = 0

  static func add(to cell: UIView) {
    if cell.subviews.contains(where: { $0 is HCellWidthObserver }) { return }
    let observer = HCellWidthObserver(
      frame: CGRect(x: 0, y: 0, width: cell.bounds.width, height: 0))
    observer.lastWidth = observer.bounds.width
    observer.autoresizingMask = .flexibleWidth
    observer.isHidden = true
    observer.isUserInteractionEnabled = false
    cell.addSubview(observer)
  }

  override var frame: CGRect {
    didSet { layOutCell() }
  }

  override var bounds: CGRect {
    didSet { layOutCell() }
  }

  private func layOutCell() {
    guard let cell = superview, bounds.width != lastWidth else { return }
    lastWidth = bounds.width
    cell.layoutIfNeeded()
  }
}
