// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, FrameLayout of AOSP's android17-qpr2-release.

#include "hydroid/view/FrameLayout.h"

#include <algorithm>

#include "hydroid/view/Gravity.h"

namespace hydroid::view {

namespace {

const FrameLayout::LayoutParams& paramsOf(const View& child) {
  return static_cast<const FrameLayout::LayoutParams&>(*child.getLayoutParams());
}

}  // namespace

FrameLayout::LayoutParams::LayoutParams(const view::LayoutParams& source)
    : MarginLayoutParams(source) {
  if (const auto* same = dynamic_cast<const LayoutParams*>(&source)) gravity = same->gravity;
}

std::shared_ptr<view::LayoutParams> FrameLayout::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>(LayoutParams::kMatchParent, LayoutParams::kMatchParent);
}

std::shared_ptr<view::LayoutParams> FrameLayout::generateLayoutParams(
    const std::shared_ptr<view::LayoutParams>& source) {
  return std::make_shared<LayoutParams>(*source);
}

bool FrameLayout::checkLayoutParams(const view::LayoutParams& params) const {
  return dynamic_cast<const LayoutParams*>(&params) != nullptr;
}

void FrameLayout::onViewRemoved(View& child) {
  std::replace(matchParentChildren_.begin(), matchParentChildren_.end(), &child,
               static_cast<View*>(nullptr));
}

void FrameLayout::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  // Those that want the size of a parent which has none yet are measured again when it does.
  const bool measureMatchParentChildren = widthSpec.mode() != MeasureSpec::Mode::Exactly ||
                                          heightSpec.mode() != MeasureSpec::Mode::Exactly;
  matchParentChildren_.clear();

  Int maxWidth, maxHeight;
  int32_t childState = 0;
  for (int32_t i = 0; i < getChildCount(); ++i) {
    View& child = *getChildAt(i);
    if (!measureAllChildren_ && child.getVisibility() == Visibility::Gone) continue;
    measureChildWithMargins(child, widthSpec, 0, heightSpec, 0);
    // It may have gone to a parent of another kind, which Android would fail for.
    if (!checkLayoutParams(*child.getLayoutParams())) continue;
    const LayoutParams& params = paramsOf(child);
    maxWidth = max(maxWidth, child.getMeasuredWidth() + params.leftMargin + params.rightMargin);
    maxHeight = max(maxHeight, child.getMeasuredHeight() + params.topMargin + params.bottomMargin);
    childState |= child.getMeasuredState();
    if (measureMatchParentChildren && (params.width == LayoutParams::kMatchParent ||
                                       params.height == LayoutParams::kMatchParent)) {
      matchParentChildren_.push_back(&child);
    }
  }

  const Int horizontalPadding = getPaddingLeft() + getPaddingRight();
  const Int verticalPadding = getPaddingTop() + getPaddingBottom();
  maxWidth = max(maxWidth + horizontalPadding, getSuggestedMinimumWidth());
  maxHeight = max(maxHeight + verticalPadding, getSuggestedMinimumHeight());
  setMeasuredDimension(resolveSizeAndState(maxWidth, widthSpec, childState),
                       resolveSizeAndState(maxHeight, heightSpec, Int(childState) << 16));

  // A single one has set the size itself.
  if (matchParentChildren_.size() < 2) return;
  for (View* child : matchParentChildren_) {
    if (!child) continue;
    const LayoutParams& params = paramsOf(*child);
    const Int horizontal = horizontalPadding + params.leftMargin + params.rightMargin;
    const Int vertical = verticalPadding + params.topMargin + params.bottomMargin;
    child->measure(params.width == LayoutParams::kMatchParent
                       ? MeasureSpec::exactly(max(0, getMeasuredWidth() - horizontal))
                       : getChildMeasureSpec(widthSpec, horizontal, params.width),
                   params.height == LayoutParams::kMatchParent
                       ? MeasureSpec::exactly(max(0, getMeasuredHeight() - vertical))
                       : getChildMeasureSpec(heightSpec, vertical, params.height));
  }
}

void FrameLayout::onLayout(bool, Int left, Int top, Int right, Int bottom) {
  const Int parentLeft = getPaddingLeft();
  const Int parentRight = right - left - getPaddingRight();
  const Int parentTop = getPaddingTop();
  const Int parentBottom = bottom - top - getPaddingBottom();

  // One that a child adds has no size yet, and is not to have its place either.
  const int32_t count = getChildCount();
  for (int32_t i = 0; i < std::min(count, getChildCount()); ++i) {
    View& child = *getChildAt(i);
    if (child.getVisibility() == Visibility::Gone) continue;
    const LayoutParams& params = paramsOf(child);
    const Int width = child.getMeasuredWidth();
    const Int height = child.getMeasuredHeight();
    const int32_t gravity = params.gravity == LayoutParams::kUnspecifiedGravity
                                ? gravity::kTop | gravity::kStart
                                : params.gravity;

    Int childLeft;
    switch (gravity::getAbsolute(gravity, getLayoutDirection()) & gravity::kHorizontalMask) {
      case gravity::kCenterHorizontal:
        childLeft = parentLeft + (parentRight - parentLeft - width) / 2 + params.leftMargin -
                    params.rightMargin;
        break;
      case gravity::kRight: childLeft = parentRight - width - params.rightMargin; break;
      default: childLeft = parentLeft + params.leftMargin;
    }

    Int childTop;
    switch (gravity & gravity::kVerticalMask) {
      case gravity::kCenterVertical:
        childTop = parentTop + (parentBottom - parentTop - height) / 2 + params.topMargin -
                   params.bottomMargin;
        break;
      case gravity::kBottom: childTop = parentBottom - height - params.bottomMargin; break;
      default: childTop = parentTop + params.topMargin;
    }

    child.layout(childLeft, childTop, childLeft + width, childTop + height);
  }
}

}  // namespace hydroid::view
