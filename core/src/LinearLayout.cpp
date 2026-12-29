// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, LinearLayout of AOSP's android17-qpr2-release.

#include "hydroid/view/LinearLayout.h"

#include <optional>
#include <stdexcept>

#include "PlacedChildren.h"

namespace hydroid::view {

namespace {

constexpr int32_t kMeasuredHeightStateShift = 16;

// Indices of maxAscent_ and maxDescent_.
constexpr size_t kIndexTop = 1;
constexpr size_t kIndexBottom = 2;

bool isGone(const View& child) { return child.getVisibility() == Visibility::Gone; }

// What a child of `weight` gets of the space that is left.
Int shareOf(Int remainingExcess, float weight, float remainingWeightSum) {
  return Int::fromFloat(weight * static_cast<float>(int32_t{remainingExcess}) / remainingWeightSum);
}

// Has a size of the params be another one for a measure, also where that fails.
class TemporarySize {
 public:
  TemporarySize(int32_t& size, int32_t other) : size_(size), old_(size) { size = other; }
  ~TemporarySize() { size_ = old_; }
  TemporarySize(const TemporarySize&) = delete;
  TemporarySize& operator=(const TemporarySize&) = delete;

 private:
  int32_t& size_;
  const int32_t old_;
};

}  // namespace

LinearLayout::LayoutParams::LayoutParams(const view::LayoutParams& source)
    : MarginLayoutParams(source) {
  if (const auto* same = dynamic_cast<const LayoutParams*>(&source)) {
    weight = same->weight;
    gravity = same->gravity;
  }
}

std::shared_ptr<view::LayoutParams> LinearLayout::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>(orientation_ == Orientation::Horizontal
                                            ? LayoutParams::kWrapContent
                                            : LayoutParams::kMatchParent,
                                        LayoutParams::kWrapContent);
}

std::shared_ptr<view::LayoutParams> LinearLayout::generateLayoutParams(
    const std::shared_ptr<view::LayoutParams>& source) {
  return std::make_shared<LayoutParams>(*source);
}

bool LinearLayout::checkLayoutParams(const view::LayoutParams& params) const {
  return dynamic_cast<const LayoutParams*>(&params) != nullptr;
}

LinearLayout::LayoutParams& LinearLayout::paramsOf(const View& child) {
  return static_cast<LayoutParams&>(*child.getLayoutParams());
}

void LinearLayout::setOrientation(Orientation orientation) {
  if (orientation == orientation_) return;
  orientation_ = orientation;
  requestLayout();
}

void LinearLayout::setGravity(int32_t gravity) {
  if (gravity == gravity_) return;
  if ((gravity & gravity::kRelativeHorizontalMask) == 0) gravity |= gravity::kStart;
  if ((gravity & gravity::kVerticalMask) == 0) gravity |= gravity::kTop;
  gravity_ = gravity;
  requestLayout();
}

void LinearLayout::setBaselineAlignedChildIndex(int32_t index) {
  if (index < -1 || index >= getChildCount()) {
    throw std::out_of_range("The index of the baseline aligned child is out of range");
  }
  baselineAlignedChildIndex_ = index;
}

void LinearLayout::setShowDividers(int32_t showDividers) {
  if (showDividers == showDividers_) return;
  showDividers_ = showDividers;
  requestLayout();
}

void LinearLayout::setDividerSize(int32_t width, int32_t height) {
  if (width == dividerWidth_ && height == dividerHeight_) return;
  dividerWidth_ = width;
  dividerHeight_ = height;
  requestLayout();
}

int32_t LinearLayout::getBaseline() {
  if (baselineAlignedChildIndex_ < 0) return View::getBaseline();
  View* child = getChildAt(baselineAlignedChildIndex_);
  if (!child) {
    throw std::logic_error("The index of the baseline aligned child is out of bounds");
  }
  // Kept, as the child may go to another kind of parent as it is asked.
  const auto held = child->getLayoutParams();
  const LayoutParams& params = paramsOf(*child);
  const int32_t childBaseline = child->getBaseline();
  if (childBaseline == -1) {
    if (baselineAlignedChildIndex_ == 0) return -1;
    throw std::logic_error("The baseline aligned child has no baseline");
  }

  Int childTop = baselineChildTop_;
  if (orientation_ == Orientation::Vertical) {
    switch (gravity_ & gravity::kVerticalMask) {
      case gravity::kBottom: childTop = getHeight() - getPaddingBottom() - totalLength_; break;
      case gravity::kCenterVertical:
        childTop += (getHeight() - getPaddingTop() - getPaddingBottom() - totalLength_) / 2;
        break;
      default: break;
    }
  }
  return childTop + params.topMargin + childBaseline;
}

bool LinearLayout::hasDividerBeforeChildAt(int32_t index) const {
  if (showDividers_ == kShowDividerNone) return false;
  if (index == getVirtualChildCount()) return (showDividers_ & kShowDividerEnd) != 0;
  for (int32_t i = index - 1; i >= 0; --i) {
    const View* child = getVirtualChildAt(i);
    if (child && !isGone(*child)) return (showDividers_ & kShowDividerMiddle) != 0;
  }
  return (showDividers_ & kShowDividerBeginning) != 0;
}

std::vector<View*> LinearLayout::getVirtualChildren() const {
  std::vector<View*> children(static_cast<size_t>(getVirtualChildCount()));
  for (size_t i = 0; i < children.size(); ++i) {
    children[i] = getVirtualChildAt(static_cast<int32_t>(i));
  }
  return children;
}

std::vector<bool> LinearLayout::findDividers(bool after) const {
  const int32_t count = getVirtualChildCount();
  std::vector<bool> dividers(static_cast<size_t>(count));
  if (showDividers_ == kShowDividerNone) return dividers;
  // As hasDividerBeforeChildAt(), but in one go, however many are gone.
  bool isAnyShown = false;
  for (int32_t i = 0; i < count; ++i) {
    const int32_t index = after ? count - 1 - i : i;
    const int32_t atEdge = after ? kShowDividerEnd : kShowDividerBeginning;
    dividers[static_cast<size_t>(index)] =
        (showDividers_ & (isAnyShown ? kShowDividerMiddle : atEdge)) != 0;
    const View* child = getVirtualChildAt(index);
    if (child && !isGone(*child)) isAnyShown = true;
  }
  return dividers;
}

std::vector<LinearLayout::Step> LinearLayout::findSteps() {
  std::vector<Step> steps(static_cast<size_t>(getVirtualChildCount()));
  for (size_t i = 0; i < steps.size(); ++i) {
    const auto index = static_cast<int32_t>(i);
    const View* child = getVirtualChildAt(index);
    if (!child) continue;
    steps[i] = {getChildrenSkipCount(*child, index), getLocationOffset(*child),
                getNextLocationOffset(*child)};
  }
  return steps;
}

void LinearLayout::measureChildBeforeLayout(View& child, int32_t, MeasureSpec widthSpec,
                                            Int totalWidth, MeasureSpec heightSpec,
                                            Int totalHeight) {
  measureChildWithMargins(child, widthSpec, totalWidth, heightSpec, totalHeight);
}

void LinearLayout::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  if (orientation_ == Orientation::Vertical) {
    measureVertical(widthSpec, heightSpec);
  } else {
    measureHorizontal(widthSpec, heightSpec);
  }
}

void LinearLayout::measureVertical(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  totalLength_ = 0;
  Int maxWidth;
  int32_t childState = 0;
  Int alternativeMaxWidth, weightedMaxWidth;
  bool allFillParent = true;
  float totalWeight = 0;

  const int32_t count = getVirtualChildCount();
  const bool exactWidth = widthSpec.mode() == MeasureSpec::Mode::Exactly;
  const bool exactHeight = heightSpec.mode() == MeasureSpec::Mode::Exactly;

  bool matchWidth = false;
  bool skippedMeasure = false;
  Int largestChildHeight = std::numeric_limits<int32_t>::min();
  Int consumedExcessSpace;
  int32_t nonSkippedChildCount = 0;

  // How tall each child is, and the largest width.
  for (int32_t i = 0; i < count; ++i) {
    View* virtualChild = getVirtualChildAt(i);
    if (!virtualChild) {
      totalLength_ += measureNullChild(i);
      continue;
    }
    View& child = *virtualChild;
    if (isGone(child)) {
      i += getChildrenSkipCount(child, i);
      continue;
    }

    ++nonSkippedChildCount;
    if (hasDividerBeforeChildAt(i)) totalLength_ += dividerHeight_;

    LayoutParams& params = paramsOf(child);
    totalWeight += params.weight;

    const bool useExcessSpace = params.height == 0 && params.weight > 0;
    if (exactHeight && useExcessSpace) {
      // It has only a share of what is left, and is measured below when that is known.
      totalLength_ = max(totalLength_, totalLength_ + params.topMargin + params.bottomMargin);
      skippedMeasure = true;
    } else {
      // Once a child has a weight, each may have all the height, and is shrunk below.
      const Int usedHeight = totalWeight == 0 ? totalLength_ : Int(0);
      {
        // With no height to share yet, it is as tall as it likes to be.
        std::optional<TemporarySize> wrapping;
        if (useExcessSpace) wrapping.emplace(params.height, LayoutParams::kWrapContent);
        measureChildBeforeLayout(child, i, widthSpec, 0, heightSpec, usedHeight);
      }

      const Int childHeight = child.getMeasuredHeight();
      if (useExcessSpace) consumedExcessSpace += childHeight;

      totalLength_ = max(totalLength_, totalLength_ + childHeight + params.topMargin +
                                           params.bottomMargin + getNextLocationOffset(child));
      if (useLargestChild_) largestChildHeight = max(childHeight, largestChildHeight);
    }

    if (baselineAlignedChildIndex_ >= 0 && baselineAlignedChildIndex_ == i + 1) {
      baselineChildTop_ = totalLength_;
    }
    if (i < baselineAlignedChildIndex_ && params.weight > 0) {
      throw std::logic_error("A child above the baseline aligned one has a weight");
    }

    bool matchWidthLocally = false;
    if (!exactWidth && params.width == LayoutParams::kMatchParent) {
      // It is measured again when the width of the layout is known.
      matchWidth = true;
      matchWidthLocally = true;
    }

    const Int margin = Int(params.leftMargin) + params.rightMargin;
    const Int measuredWidth = child.getMeasuredWidth() + margin;
    maxWidth = max(maxWidth, measuredWidth);
    childState |= child.getMeasuredState();

    allFillParent = allFillParent && params.width == LayoutParams::kMatchParent;
    Int& widthOfItsKind = params.weight > 0 ? weightedMaxWidth : alternativeMaxWidth;
    widthOfItsKind = max(widthOfItsKind, matchWidthLocally ? margin : measuredWidth);

    i += getChildrenSkipCount(child, i);
  }

  if (nonSkippedChildCount > 0 && hasDividerBeforeChildAt(count)) totalLength_ += dividerHeight_;

  if (useLargestChild_ && !exactHeight) {
    totalLength_ = 0;
    for (int32_t i = 0; i < count; ++i) {
      View* child = getVirtualChildAt(i);
      if (!child) {
        totalLength_ += measureNullChild(i);
        continue;
      }
      if (isGone(*child)) {
        i += getChildrenSkipCount(*child, i);
        continue;
      }
      const LayoutParams& params = paramsOf(*child);
      totalLength_ = max(totalLength_, totalLength_ + largestChildHeight + params.topMargin +
                                           params.bottomMargin + getNextLocationOffset(*child));
    }
  }

  totalLength_ += getPaddingTop() + getPaddingBottom();
  const Int heightSizeAndState =
      resolveSizeAndState(max(totalLength_, getSuggestedMinimumHeight()), heightSpec, 0);
  const Int heightSize = heightSizeAndState & kMeasuredSizeMask;

  // Children with a weight take up what is left, or give up what is missing.
  Int remainingExcess = heightSize - totalLength_ + consumedExcessSpace;
  if (skippedMeasure || totalWeight > 0) {
    float remainingWeightSum = weightSum_ > 0 ? weightSum_ : totalWeight;
    totalLength_ = 0;

    for (int32_t i = 0; i < count; ++i) {
      View* virtualChild = getVirtualChildAt(i);
      if (!virtualChild || isGone(*virtualChild)) continue;
      View& child = *virtualChild;

      const LayoutParams& params = paramsOf(child);
      if (params.weight > 0) {
        const Int share = shareOf(remainingExcess, params.weight, remainingWeightSum);
        remainingExcess -= share;
        remainingWeightSum -= params.weight;

        Int childHeight;
        if (useLargestChild_ && !exactHeight) {
          childHeight = largestChildHeight;
        } else if (params.height == 0) {
          childHeight = share;
        } else {
          childHeight = child.getMeasuredHeight() + share;
        }
        child.measure(getChildMeasureSpec(widthSpec,
                                          getPaddingLeft() + getPaddingRight() + params.leftMargin +
                                              params.rightMargin,
                                          params.width),
                      MeasureSpec::exactly(max(0, childHeight)));
        childState |= child.getMeasuredState() & (kMeasuredStateMask >> kMeasuredHeightStateShift);
      }

      const Int margin = Int(params.leftMargin) + params.rightMargin;
      const Int measuredWidth = child.getMeasuredWidth() + margin;
      maxWidth = max(maxWidth, measuredWidth);

      const bool matchWidthLocally = !exactWidth && params.width == LayoutParams::kMatchParent;
      alternativeMaxWidth = max(alternativeMaxWidth, matchWidthLocally ? margin : measuredWidth);
      allFillParent = allFillParent && params.width == LayoutParams::kMatchParent;

      totalLength_ = max(totalLength_, totalLength_ + child.getMeasuredHeight() + params.topMargin +
                                           params.bottomMargin + getNextLocationOffset(child));
    }

    // Without the dividers, as in Android, which leaves them out here only for a vertical one.
    totalLength_ += getPaddingTop() + getPaddingBottom();
  } else {
    // Android makes the weighted children as tall as the largest one here, but there are none, as
    // no app gives a negative weight.
    alternativeMaxWidth = max(alternativeMaxWidth, weightedMaxWidth);
  }

  if (!allFillParent && !exactWidth) maxWidth = alternativeMaxWidth;
  maxWidth = max(maxWidth + getPaddingLeft() + getPaddingRight(), getSuggestedMinimumWidth());
  setMeasuredDimension(resolveSizeAndState(maxWidth, widthSpec, childState), heightSizeAndState);

  if (matchWidth) forceUniformWidth(heightSpec);
}

void LinearLayout::forceUniformWidth(MeasureSpec heightSpec) {
  const MeasureSpec uniformSpec = MeasureSpec::exactly(getMeasuredWidth());
  for (int32_t i = 0; i < getVirtualChildCount(); ++i) {
    View* child = getVirtualChildAt(i);
    if (!child || isGone(*child)) continue;
    LayoutParams& params = paramsOf(*child);
    if (params.width != LayoutParams::kMatchParent) continue;
    // It keeps the height it has.
    const TemporarySize measured(params.height, child->getMeasuredHeight());
    measureChildWithMargins(*child, uniformSpec, 0, heightSpec, 0);
  }
}

void LinearLayout::resetBaselines() {
  maxAscent_.fill(-1);
  maxDescent_.fill(-1);
}

void LinearLayout::addBaseline(View& child, const LayoutParams& params, Int childHeight) {
  if (!baselineAligned_) return;
  const Int childBaseline = child.getBaseline();
  if (childBaseline == -1) return;
  const int32_t gravity = (params.gravity < 0 ? gravity_ : params.gravity) & gravity::kVerticalMask;
  const auto index =
      static_cast<size_t>(((gravity >> gravity::kAxisYShift) & ~gravity::kAxisSpecified) >> 1);
  maxAscent_[index] = max(maxAscent_[index], childBaseline);
  maxDescent_[index] = max(maxDescent_[index], childHeight - childBaseline);
}

Int LinearLayout::heightOfBaselines() const {
  Int ascent = -1;
  Int descent = -1;
  for (size_t i = 0; i < maxAscent_.size(); ++i) {
    ascent = max(ascent, maxAscent_[i]);
    descent = max(descent, maxDescent_[i]);
  }
  return ascent == -1 ? Int(std::numeric_limits<int32_t>::min()) : ascent + descent;
}

void LinearLayout::measureHorizontal(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  totalLength_ = 0;
  Int maxHeight;
  int32_t childState = 0;
  Int alternativeMaxHeight, weightedMaxHeight;
  bool allFillParent = true;
  float totalWeight = 0;

  const int32_t count = getVirtualChildCount();
  const bool exactWidth = widthSpec.mode() == MeasureSpec::Mode::Exactly;
  const bool exactHeight = heightSpec.mode() == MeasureSpec::Mode::Exactly;

  bool matchHeight = false;
  bool skippedMeasure = false;
  resetBaselines();
  Int largestChildWidth = std::numeric_limits<int32_t>::min();
  Int usedExcessSpace;
  int32_t nonSkippedChildCount = 0;

  // Negative margins may make the total smaller only where the width is given.
  const auto addToTotal = [&](Int length) {
    const Int sum = totalLength_ + length;
    totalLength_ = exactWidth ? sum : max(totalLength_, sum);
  };

  // How wide each child is, and the largest height.
  for (int32_t i = 0; i < count; ++i) {
    View* virtualChild = getVirtualChildAt(i);
    if (!virtualChild) {
      totalLength_ += measureNullChild(i);
      continue;
    }
    View& child = *virtualChild;
    if (isGone(child)) {
      i += getChildrenSkipCount(child, i);
      continue;
    }

    ++nonSkippedChildCount;
    if (hasDividerBeforeChildAt(i)) totalLength_ += dividerWidth_;

    LayoutParams& params = paramsOf(child);
    totalWeight += params.weight;

    const bool useExcessSpace = params.width == 0 && params.weight > 0;
    if (exactWidth && useExcessSpace) {
      // It has only a share of what is left, and is measured below when that is known.
      addToTotal(Int(params.leftMargin) + params.rightMargin);
      if (baselineAligned_) {
        // Its baseline is needed before that.
        child.measure(MeasureSpec::unspecified(widthSpec.size()),
                      MeasureSpec::unspecified(heightSpec.size()));
      } else {
        skippedMeasure = true;
      }
    } else {
      // Once a child has a weight, each may have all the width, and is shrunk below.
      const Int usedWidth = totalWeight == 0 ? totalLength_ : Int(0);
      {
        // With no width to share yet, it is as wide as it likes to be.
        std::optional<TemporarySize> wrapping;
        if (useExcessSpace) wrapping.emplace(params.width, LayoutParams::kWrapContent);
        measureChildBeforeLayout(child, i, widthSpec, usedWidth, heightSpec, 0);
      }

      const Int childWidth = child.getMeasuredWidth();
      if (useExcessSpace) usedExcessSpace += childWidth;

      addToTotal(childWidth + params.leftMargin + params.rightMargin +
                 getNextLocationOffset(child));
      if (useLargestChild_) largestChildWidth = max(childWidth, largestChildWidth);
    }

    bool matchHeightLocally = false;
    if (!exactHeight && params.height == LayoutParams::kMatchParent) {
      // It is measured again when the height of the layout is known.
      matchHeight = true;
      matchHeightLocally = true;
    }

    const Int margin = Int(params.topMargin) + params.bottomMargin;
    const Int childHeight = child.getMeasuredHeight() + margin;
    childState |= child.getMeasuredState();
    addBaseline(child, params, childHeight);
    maxHeight = max(maxHeight, childHeight);

    allFillParent = allFillParent && params.height == LayoutParams::kMatchParent;
    Int& heightOfItsKind = params.weight > 0 ? weightedMaxHeight : alternativeMaxHeight;
    heightOfItsKind = max(heightOfItsKind, matchHeightLocally ? margin : childHeight);

    i += getChildrenSkipCount(child, i);
  }

  if (nonSkippedChildCount > 0 && hasDividerBeforeChildAt(count)) totalLength_ += dividerWidth_;
  maxHeight = max(maxHeight, heightOfBaselines());

  if (useLargestChild_ && !exactWidth) {
    totalLength_ = 0;
    nonSkippedChildCount = 0;
    for (int32_t i = 0; i < count; ++i) {
      View* child = getVirtualChildAt(i);
      if (!child) {
        totalLength_ += measureNullChild(i);
        continue;
      }
      if (isGone(*child)) {
        i += getChildrenSkipCount(*child, i);
        continue;
      }
      ++nonSkippedChildCount;
      if (hasDividerBeforeChildAt(i)) totalLength_ += dividerWidth_;
      const LayoutParams& params = paramsOf(*child);
      addToTotal(largestChildWidth + params.leftMargin + params.rightMargin +
                 getNextLocationOffset(*child));
    }
    if (nonSkippedChildCount > 0 && hasDividerBeforeChildAt(count)) totalLength_ += dividerWidth_;
  }

  totalLength_ += getPaddingLeft() + getPaddingRight();
  const Int widthSizeAndState =
      resolveSizeAndState(max(totalLength_, getSuggestedMinimumWidth()), widthSpec, 0);
  const Int widthSize = widthSizeAndState & kMeasuredSizeMask;

  // Children with a weight take up what is left, or give up what is missing.
  Int remainingExcess = widthSize - totalLength_ + usedExcessSpace;
  if (skippedMeasure || totalWeight > 0) {
    float remainingWeightSum = weightSum_ > 0 ? weightSum_ : totalWeight;
    resetBaselines();
    maxHeight = -1;
    totalLength_ = 0;
    nonSkippedChildCount = 0;

    for (int32_t i = 0; i < count; ++i) {
      View* virtualChild = getVirtualChildAt(i);
      if (!virtualChild || isGone(*virtualChild)) continue;
      View& child = *virtualChild;

      ++nonSkippedChildCount;
      if (hasDividerBeforeChildAt(i)) totalLength_ += dividerWidth_;

      const LayoutParams& params = paramsOf(child);
      if (params.weight > 0) {
        const Int share = shareOf(remainingExcess, params.weight, remainingWeightSum);
        remainingExcess -= share;
        remainingWeightSum -= params.weight;

        Int childWidth;
        if (useLargestChild_ && !exactWidth) {
          childWidth = largestChildWidth;
        } else if (params.width == 0) {
          childWidth = share;
        } else {
          childWidth = child.getMeasuredWidth() + share;
        }
        child.measure(MeasureSpec::exactly(max(0, childWidth)),
                      getChildMeasureSpec(heightSpec,
                                          getPaddingTop() + getPaddingBottom() + params.topMargin +
                                              params.bottomMargin,
                                          params.height));
        childState |= child.getMeasuredState() & kMeasuredStateMask;
      }

      addToTotal(child.getMeasuredWidth() + params.leftMargin + params.rightMargin +
                 getNextLocationOffset(child));

      const bool matchHeightLocally = !exactHeight && params.height == LayoutParams::kMatchParent;
      const Int margin = Int(params.topMargin) + params.bottomMargin;
      const Int childHeight = child.getMeasuredHeight() + margin;
      maxHeight = max(maxHeight, childHeight);
      alternativeMaxHeight = max(alternativeMaxHeight, matchHeightLocally ? margin : childHeight);
      allFillParent = allFillParent && params.height == LayoutParams::kMatchParent;
      addBaseline(child, params, childHeight);
    }

    if (nonSkippedChildCount > 0 && hasDividerBeforeChildAt(count)) totalLength_ += dividerWidth_;
    totalLength_ += getPaddingLeft() + getPaddingRight();
    maxHeight = max(maxHeight, heightOfBaselines());
  } else {
    // As in measureVertical, there are no weighted children here.
    alternativeMaxHeight = max(alternativeMaxHeight, weightedMaxHeight);
  }

  if (!allFillParent && !exactHeight) maxHeight = alternativeMaxHeight;
  maxHeight = max(maxHeight + getPaddingTop() + getPaddingBottom(), getSuggestedMinimumHeight());
  setMeasuredDimension(
      widthSizeAndState | (childState & kMeasuredStateMask),
      resolveSizeAndState(maxHeight, heightSpec, Int(childState) << kMeasuredHeightStateShift));

  if (matchHeight) forceUniformHeight(widthSpec);
}

void LinearLayout::forceUniformHeight(MeasureSpec widthSpec) {
  const MeasureSpec uniformSpec = MeasureSpec::exactly(getMeasuredHeight());
  for (int32_t i = 0; i < getVirtualChildCount(); ++i) {
    View* child = getVirtualChildAt(i);
    if (!child || isGone(*child)) continue;
    LayoutParams& params = paramsOf(*child);
    if (params.height != LayoutParams::kMatchParent) continue;
    // It keeps the width it has.
    const TemporarySize measured(params.width, child->getMeasuredWidth());
    measureChildWithMargins(*child, widthSpec, 0, uniformSpec, 0);
  }
}

void LinearLayout::onRtlPropertiesChanged(LayoutDirection direction) {
  if (static_cast<int32_t>(direction) == lastDirection_) return;
  lastDirection_ = static_cast<int32_t>(direction);
  if (orientation_ == Orientation::Horizontal) requestLayout();
}

void LinearLayout::onLayout(bool, Int left, Int top, Int right, Int bottom) {
  if (orientation_ == Orientation::Vertical) {
    layoutVertical(right - left, bottom - top);
  } else {
    layoutHorizontal(right - left, bottom - top);
  }
}

void LinearLayout::layoutVertical(Int width, Int height) {
  const Int childRight = width - getPaddingRight();
  const Int childSpace = width - getPaddingLeft() - getPaddingRight();

  // totalLength_ has the padding in it.
  Int childTop = getPaddingTop();
  switch (gravity_ & gravity::kVerticalMask) {
    case gravity::kBottom: childTop += height - totalLength_; break;
    case gravity::kCenterVertical: childTop += (height - totalLength_) / 2; break;
    default: break;
  }

  const PlacedChildren children(*this, getVirtualChildren());
  const std::vector<bool> dividers = findDividers(false);
  const std::vector<Step> steps = findSteps();
  for (int32_t i = 0; i < children.size(); ++i) {
    View* virtualChild = children[i];
    if (!virtualChild) {
      childTop += measureNullChild(i);
      continue;
    }
    View& child = *virtualChild;
    if (isGone(child)) continue;

    const Int childWidth = child.getMeasuredWidth();
    const Int childHeight = child.getMeasuredHeight();
    const LayoutParams& params = paramsOf(child);
    const int32_t gravity =
        params.gravity < 0 ? gravity_ & gravity::kRelativeHorizontalMask : params.gravity;

    Int childLeft;
    switch (gravity::getAbsolute(gravity, getLayoutDirection()) & gravity::kHorizontalMask) {
      case gravity::kCenterHorizontal:
        childLeft = getPaddingLeft() + (childSpace - childWidth) / 2 + params.leftMargin -
                    params.rightMargin;
        break;
      case gravity::kRight: childLeft = childRight - childWidth - params.rightMargin; break;
      default: childLeft = getPaddingLeft() + params.leftMargin;
    }

    if (dividers[static_cast<size_t>(i)]) childTop += dividerHeight_;
    childTop += params.topMargin;
    const Step& step = steps[static_cast<size_t>(i)];
    const Int top = childTop + step.offset;
    child.layout(childLeft, top, childLeft + childWidth, top + childHeight);
    childTop += childHeight + params.bottomMargin + step.nextOffset;

    i += step.skipped;
  }
}

void LinearLayout::layoutHorizontal(Int width, Int height) {
  const Int childBottom = height - getPaddingBottom();
  const Int childSpace = height - getPaddingTop() - getPaddingBottom();

  // totalLength_ has the padding in it.
  Int childLeft = getPaddingLeft();
  switch (gravity::getAbsolute(gravity_ & gravity::kRelativeHorizontalMask, getLayoutDirection())) {
    case gravity::kRight: childLeft += width - totalLength_; break;
    case gravity::kCenterHorizontal: childLeft += (width - totalLength_) / 2; break;
    default: break;
  }

  // From left to right, so the last child is the first where the layout is right to left.
  const bool rtl = isLayoutRtl();
  const PlacedChildren children(*this, getVirtualChildren());
  const std::vector<bool> dividers = findDividers(rtl);
  const std::vector<Step> steps = findSteps();
  for (int32_t i = 0; i < children.size(); ++i) {
    const int32_t index = rtl ? children.size() - 1 - i : i;
    View* virtualChild = children[index];
    if (!virtualChild) {
      childLeft += measureNullChild(index);
      continue;
    }
    View& child = *virtualChild;
    if (isGone(child)) continue;

    const Int childWidth = child.getMeasuredWidth();
    const Int childHeight = child.getMeasuredHeight();
    const LayoutParams& params = paramsOf(child);
    const Int childBaseline =
        baselineAligned_ && params.height != LayoutParams::kMatchParent ? child.getBaseline() : -1;

    Int childTop;
    switch ((params.gravity < 0 ? gravity_ : params.gravity) & gravity::kVerticalMask) {
      case gravity::kTop:
        childTop = getPaddingTop() + params.topMargin;
        if (childBaseline != -1) childTop += maxAscent_[kIndexTop] - childBaseline;
        break;
      case gravity::kCenterVertical:
        childTop = getPaddingTop() + (childSpace - childHeight) / 2 + params.topMargin -
                   params.bottomMargin;
        break;
      case gravity::kBottom:
        childTop = childBottom - childHeight - params.bottomMargin;
        if (childBaseline != -1) {
          childTop -= maxDescent_[kIndexBottom] - (childHeight - childBaseline);
        }
        break;
      default: childTop = getPaddingTop();
    }

    if (dividers[static_cast<size_t>(index)]) childLeft += dividerWidth_;
    childLeft += params.leftMargin;
    const Step& step = steps[static_cast<size_t>(index)];
    const Int left = childLeft + step.offset;
    child.layout(left, childTop, left + childWidth, childTop + childHeight);
    childLeft += childWidth + params.rightMargin + step.nextOffset;

    i += step.skipped;
  }
}

}  // namespace hydroid::view
