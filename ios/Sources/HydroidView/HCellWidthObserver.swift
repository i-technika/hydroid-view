import UIKit

/// Lays out the cell it is in as soon as that has another width. A cell that sizes itself is asked
/// for its height before it is laid out, and an `HView` in it would still say the one for the width
/// it had. As of iOS 26 the cell is not always asked again when it tells that this was wrong.
///
/// It has no height and is hidden. UIKit gives it the width of the cell along with the cell itself.
final class HCellWidthObserver: UIView {
  private var lastWidth: CGFloat = 0

  /// The cell got its width as it was waiting to be used again, when UIKit does not lay it out.
  private var isLate = false

  static func add(to cell: UIView) {
    if observer(in: cell) != nil { return }
    let observer = HCellWidthObserver(
      frame: CGRect(x: 0, y: 0, width: cell.bounds.width, height: 0))
    observer.lastWidth = observer.bounds.width
    observer.autoresizingMask = .flexibleWidth
    observer.isHidden = true
    observer.isUserInteractionEnabled = false
    cell.addSubview(observer)
  }

  /// For an `HView` that is asked for its size, which is the first that is heard of a cell that is
  /// used again.
  static func layOutIfLate(_ cell: UIView) {
    guard let observer = observer(in: cell), observer.isLate, !cell.isHidden else { return }
    observer.isLate = false
    cell.setNeedsLayout()
    cell.layoutIfNeeded()
  }

  private static func observer(in cell: UIView) -> HCellWidthObserver? {
    for case let observer as HCellWidthObserver in cell.subviews { return observer }
    return nil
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
    if cell.isHidden {
      isLate = true
      // They would not be asked if nothing else in them changes.
      HCellWidthObserver.invalidateSizes(in: cell)
    } else {
      cell.layoutIfNeeded()
    }
  }

  private static func invalidateSizes(in view: UIView) {
    for subview in view.subviews {
      if subview is HView {
        subview.invalidateIntrinsicContentSize()
      } else {
        invalidateSizes(in: subview)
      }
    }
  }
}
