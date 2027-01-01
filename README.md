# hydroid-view

Android's view system on UIKit, GTK4 and WinUI 3: the same layouts give the same positions as on
Android. Resources come from [hydroid-res](https://github.com/i-technika/hydroid-res).

**In development.** Nothing here is ready to use yet.

- A Hydroid view is a view of its platform: on iOS `HView` inherits `UIView`. It can sit in an
  existing screen, in any view of the platform. A Hydroid layout only takes Hydroid views, as one of
  Android only takes those of Android. A view of the platform goes in one that holds it.
- Measuring and layout are one C++ library, `core/`, that knows no UI framework. Each platform adds
  the views that use it; `ios/` has those for iOS, in Swift.

## Using it on iOS

The classes have the names of Android with an `H` before them: `HFrameLayout`, `HLinearLayout`,
`HRelativeLayout`, `HTableLayout`, `HGridLayout` and `HConstraintLayout`, with `HSpace`,
`HViewStub`, `HGuideline`, `HBarrier`, `HGroup`, `HPlaceholder` and `HFlow`. `HNativeView` holds a
view of UIKit. All sizes are in pixels, as in Android.

```swift
let avatar = UIImageView(image: image)
let name = UILabel()

let row = HLinearLayout(.horizontal)
row.setPadding(24, 24, 24, 24)
row.addView(HNativeView(avatar), HLinearLayout.LayoutParams(width: 120, height: 120))
row.addView(
  HNativeView(name), HLinearLayout.LayoutParams(width: 0, height: wrapContent, weight: 1))

// By constraints or by its frame, like any other view of UIKit.
stackView.addArrangedSubview(row)
```

Here `wrapContent` is `HViewGroup.LayoutParams.wrapContent`.

- The children of a layout are `HView`s, which have `layoutParams`, `viewId` and `visibility`. A
  view of UIKit goes in an `HNativeView`, which has the size its view wants and the padding around
  it. Everything a layout is told of a view is told to the `HNativeView`: `layoutParams`,
  `visibility`, `removeFromSuperview()`, the order of the views and the `zPosition` of the layer.
  The `superview` of the view itself is the `HNativeView`. If only that view is hidden, by
  `isHidden`, its room stays.
- A view of UIKit that is added to a layout by `addSubview(_:)` is no child of it. The layout does
  not place it, so that it can lie over the others by its frame or by constraints. There is a line
  in the log for the first one of each class.
- In a storyboard, put the view of UIKit in a view with the class `HNativeView`. That has the first
  view in it as its own. Set `layoutParams` in code. Any other view in it is not laid out, as a badge.
- If there is a badge in an `HNativeView`, set its `nativeView` to nil before you add that view to
  another one. Else the badge is taken for the new `nativeView`, and is removed as you set that.
- A layout does not hear of a view of UIKit that wants another size, as a label with a new text.
  Call `requestLayout()` on the `HNativeView` then, also if the label is in a card or a
  `UIStackView` in that. An `HView` does that by itself. A layout does see to it when the text size
  or the scale of the screen changes. In a `layoutSubviews()` only call it if something has changed,
  as a layout for each layout never ends.
- To have a change laid out at once, as in an animation, call `layoutIfNeeded()` on the outermost
  layout, or on a view around it if that is in a window. On a layout or a view in that one it does
  nothing, as the outermost one lays out all of them.
- To hide or show a view in a `UIStackView` that is in an `HNativeView`, set its `isHidden` and call
  `requestLayout()` on the `HNativeView` after that, in the same animation if there is one. An
  `HView` in the stack only needs its `visibility` set, which does both. Each call asks all stacks
  for their size, so for many views at once set `isHidden` on all of them and then call
  `requestLayout()` once. Do not leave it out for a change outside of an
  animation: an animation that takes no time, or is of SwiftUI, only has the stack look again if
  other views are hidden than at the last call. In a `UIView.performWithoutAnimation` in an animation
  the stack may keep the room of what is hidden. Call it again after the animation then. The layout
  has to be in a window for this. As a label is shown in a horizontal stack that is too narrow for
  all that is in it, the label or what is next to it may jump as the animation starts. The stack has
  the right size in the end.
- As in Android, `requestLayout()` does nothing in `onMeasure`, nor in `onLayout` for a view that is
  still to get its place in that layout: the view itself, those it is in and those that come after
  it. Call it later from there, as with `DispatchQueue.main.async`. Only in a layout that a request
  in the one before led to does it count for all views, and has them laid out once more, unless the
  view is hidden or leaves later in that layout.
- In a view of UIKit a layout has an `intrinsicContentSize`. Until it was laid out once it does not
  know its width, and has the height of lines that do not wrap. It corrects that at once. Set
  `preferredMaxLayoutWidth`, as on a `UILabel`, to have the height from the start, as for
  `systemLayoutSizeFitting`.
- In SwiftUI a layout with a long text may get wider than the screen, as a `UILabel` does there. Call
  `setContentCompressionResistancePriority(.defaultLow, for: .horizontal)` on it in `makeUIView` of
  the `UIViewRepresentable`, or on iOS 16 or later return its `sizeThatFits(_:)` in
  `sizeThatFits(_:uiView:context:)`.
- `sizeThatFits(_:)` has the height a layout needs for the width, as that of a `UILabel`. If there is
  something in it whose height goes by its width, it is no wider than that, even if something else in
  it has no room. That is each text that may have more than one line, even if it has only one now, and
  a view that keeps its proportions, for example. If there is none, it is as wide as all in it needs.
  So `sizeToFit()` makes a layout higher for a longer text with `numberOfLines = 0`, and wider if all
  of its texts have `numberOfLines = 1`. A picture that is given a height, or is in an `HTableLayout`
  or a `UIStackView`, has the same height for each width, so give it a width too if it may be wider
  than the screen. In the `titleView` of a navigation bar, use labels with a single line, and no
  `HTableLayout` with a column that may shrink: as in Android, that has no room for it where there is
  no limit. Call `sizeToFit()` on a layout there after a change of its content, as the bar does not
  ask for its size again.
- A layout with a list in it, as a `UITableView`, a `UICollectionView` or a `UITextView` that scrolls,
  takes the height that is left next to views of UIKit, in constraints or in a vertical
  `UIStackView`. It has a vertical hugging priority of 1 and a compression resistance of 250 for that,
  unless you set them, or the list has a height that is fixed. Where something else is to take what
  is left, as a map or a picture, set those two on the layout yourself. With the priorities that all
  views have UIKit may take the height from either, and have a label above the layout fill the screen
  or not show it at all.
- UIKit does not know of the baselines in a layout. A `UIStackView` goes by its top for
  `.firstBaseline` and by its bottom for `.lastBaseline`.
- An `HView` with no size of its own takes all there is with `wrapContent`, as in Android, if there is
  a limit. Give it a size: in a layout that UIKit asks for its height there is none at first, and the
  others may get no room when the layout then has that height.
- A layout works in a `UITableViewCell` or `UICollectionViewCell` that sizes itself on iOS 16 or
  later. Have constraints place it in the `contentView`, or in a view in that. It adds a hidden view
  next to it, which tells UIKit the height for each width, so its own `intrinsicContentSize` has no
  height there. So do not put it right in a vertical `UIStackView` that is `.fillProportionally`,
  which goes by that height. A layout that is the content view itself, as that of a
  `UIContentConfiguration` can be, may have the height for the width before. Put it in a `UIView`
  for that.
- The same goes for a header or footer that sizes itself, with the layout in the `contentView` of
  a `UITableViewHeaderFooterView` or in a `UICollectionReusableView`. In a plain
  `UIView` that is the header of a section, it has the height for the width before. Call
  `beginUpdates()` and `endUpdates()` of the table after a change of the width then.
- To take a view with a layout in it to a cell that is shown already, call `removeFromSuperview()`
  on that view first, and `beginUpdates()` and `endUpdates()` of the table or
  `performBatchUpdates(_:)` of the collection view after. Otherwise the cell may keep the height for
  the width the layout had before. Do not count on `invalidateIntrinsicContentSize()` of the cell,
  as UIKit may only listen to that the first two times.
- Where a collection view layout gives cells the height of the highest one next to them, with
  `.uniformAcrossSiblings(estimate:)`, UIKit may not listen to a cell when its content changes, the
  highest one included. Call `performBatchUpdates(_:)` of the collection view after the change.
- Give a view next to two or more labels that wrap their lines, as an icon, a higher horizontal
  compression resistance than the labels. With the same one UIKit may take the room from either, and there may be
  room left under the label.
- Where a view in a layout has views in it that wrap their lines, a `UILabel`, a `UITextView` that
  does not scroll or an `HView` with such a text in it, the layout has no two of them resist
  horizontal compression just as much, as UIKit may never come to an end with that. In the order of
  `subviews`, each has a hundredth less than the one before it if they have the same, or even less
  than that where there are more than 100 of them. If there is only one it has half a hundredth less
  than you gave it, so that it gives way before what is next to it. None of them, even if it is the only one, has
  more than 999.8, and no other view there more than 999.85, so that a required one gives way to the
  width as well. They have their own again once the view leaves its `HNativeView`, or the layout if
  it is an `HView`.
- Do not have two texts that wrap their lines share the width of a horizontal `UIStackView` in a
  layout if one of them is in a view of its own, as in a card. The last lines of one may be cut, as
  the layout gives it another width than UIKit has measured it for. Use an `HLinearLayout` in place
  of the stack, with a width of 0 and a weight for each, or `.fillEqually` for the stack.
- A view of UIKit in a layout that is at the edge of the screen may have too little height at first,
  if a view in it has its own content within its `layoutMarginsGuide` or its safe area. Call
  `requestLayout()` on its `HNativeView` once more after it was laid out.
- With many views in `UIStackView`s in each other, and labels among them, a change may still take
  UIKit many seconds, in rare cases. UIKit may also crash as a view is added to a stack that is in a
  layout and got no width, as next to a label that takes it all. It does so in a view without this
  library too. Neither comes up with an `HLinearLayout` in place of the stacks.
- Give labels that wrap their lines different resistances yourself in a stack that is in no layout,
  but has one next to them, if a view of yours measures the stack with `systemLayoutSizeFitting` in
  its `layoutSubviews()` and sets its frame. UIKit may never come to an end there, as with any view
  that has a subview in place of the layout. In a cell that sizes itself this did not come up.
- Constrain what is in a `UIVisualEffectView` to its `contentView`, and the effect view itself to
  nothing but its size in the layout. If it has other constraints, or is in a card, a `UIStackView`
  or another effect view, as one for vibrancy is, UIKit asks a label in it for the height it had at
  the width before, and for that of a single line at first. Call `requestLayout()` on the
  `HNativeView` once more after it was laid out, each time its width changes. With a width
  of `wrapContent` that may not be enough. Set the `preferredMaxLayoutWidth` of the label then, and
  set it again when the width changes.
- If a layout in a `UIStackView` was hidden and is shown again by a `UIViewPropertyAnimator`, call
  `requestLayout()` on the layout once more after the animation. A label in the layout may have the
  height of a single line until then.
- A view that comes to another width and height each time it is measured needs a frame, or
  constraints that give it a width no matter what it asks for. Those to a view that is only as wide
  as this one do not. Without that, UIKit asks for its size forever.
- Do not put new `HNativeView`s with an `HView` further down in them in a group each time it is
  measured, as in its `onMeasure`, but keep the ones it has. Such an `HView` may only find out its
  width or its safe area in the layout and then asks for another one, so the layout never comes to
  an end.
- A `layoutDirection` that is set on an `HViewGroup` goes for all of the `HView`s in it, but not for
  the views of UIKit. Set the `semanticContentAttribute` of those. To take an `HNativeView` with an
  `HView` further down in it to a group with another direction, call `removeFromSuperview()` on it
  first.
- `visibility` also sets `isHidden`. A child with only `isHidden` set still takes up its
  room, as an invisible one does in Android.

## Building

The core and its tests need CMake 3.24 or later and a C++17 compiler:

```
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
```

The views for iOS are a Swift package (iOS 13 or later), which compiles the core itself:

```
xcodebuild test -scheme hydroid-view -destination 'platform=iOS Simulator,name=iPhone 16'
```

`tests/GoldenTest.cpp` compares the layouts with what Android itself does with the same views, and
`HGoldenTests.swift` does so for the first of them with the views for iOS;
[golden/](golden/README.md) has how that was recorded.

## License

Apache License 2.0. See [LICENSE](LICENSE). The layouts are ported from the Android Open Source
Project; [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) has its notice.
