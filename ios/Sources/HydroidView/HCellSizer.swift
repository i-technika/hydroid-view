import UIKit

/// Has UIKit ask an `HView` in a cell for its height with the width it is going to have. For a cell
/// that sizes itself UIKit solves the constraints for the widths first and for the heights after
/// that, but labels are the only views it tells the width in between. So this is a label. It is
/// where the view is, and says the height of the view as its own.
///
/// It is hidden, next to the view. In the view it would be one more subview of a layout.
final class HCellSizer: UILabel {
  private weak var view: HView?

  /// Next to the view, which is to have a superview.
  init(for view: HView) {
    self.view = view
    super.init(frame: .zero)
    // One without a text or with a single line is not asked again.
    text = " "
    numberOfLines = 0
    isHidden = true
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    translatesAutoresizingMaskIntoConstraints = false
    // The view says itself how wide it wants to be.
    setContentHuggingPriority(UILayoutPriority(1), for: .horizontal)
    setContentCompressionResistancePriority(UILayoutPriority(1), for: .horizontal)
    takePriorities()
    view.superview?.addSubview(self)
    NSLayoutConstraint.activate([
      leadingAnchor.constraint(equalTo: view.leadingAnchor),
      trailingAnchor.constraint(equalTo: view.trailingAnchor),
      topAnchor.constraint(equalTo: view.topAnchor),
      bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
  }

  required init?(coder: NSCoder) {
    fatalError("An HView makes it")
  }

  func takePriorities() {
    guard let view = view else { return }
    setContentHuggingPriority(view.contentHuggingPriority(for: .vertical), for: .vertical)
    setContentCompressionResistancePriority(
      view.contentCompressionResistancePriority(for: .vertical), for: .vertical)
  }

  override var intrinsicContentSize: CGSize {
    var size = super.intrinsicContentSize
    // As that of the view, which leaves its size to the constraints if there is nothing in it.
    if size.height == 0, !(view is HViewGroup) || view?.leavesHeightToConstraints == true {
      size.height = UIView.noIntrinsicMetric
    }
    return size
  }

  override func textRect(forBounds bounds: CGRect, limitedToNumberOfLines lines: Int) -> CGRect {
    CGRect(origin: bounds.origin, size: view?.sizeInCell(for: bounds.width) ?? .zero)
  }
}
