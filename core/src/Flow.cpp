// Copyright (C) 2019 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, VirtualLayout and Flow of ConstraintLayout 2.2.2.

#include "hydroid/view/Flow.h"

#include "constraint/Flow.h"

namespace hydroid::view {

using constraint::kHorizontal;
using constraint::kVertical;

Flow::Flow() : ConstraintHelper(std::make_unique<constraint::Flow>()) {}

constraint::Flow& Flow::flow() const { return static_cast<constraint::Flow&>(*widget_); }

void Flow::setVisibility(Visibility visibility) {
  ConstraintHelper::setVisibility(visibility);
  applyVisibility();
}

void Flow::updatePreLayout(bool /*isRtl*/) {
  flow().setPadding(getPaddingLeft(), getPaddingTop(), getPaddingRight(), getPaddingBottom());
}

void Flow::measureWidget(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  flow().measure(widthSpec, heightSpec);
  setMeasuredDimension(flow().getMeasuredWidth(), flow().getMeasuredHeight());
}

Flow::Orientation Flow::getOrientation() const {
  return flow().orientation == kHorizontal ? Orientation::Horizontal : Orientation::Vertical;
}

Flow::WrapMode Flow::getWrapMode() const { return static_cast<WrapMode>(flow().wrapMode); }

void Flow::setOrientation(Orientation orientation) {
  flow().orientation = orientation == Orientation::Vertical ? kVertical : kHorizontal;
  requestLayout();
}

void Flow::setWrapMode(WrapMode mode) {
  flow().wrapMode = static_cast<constraint::Flow::WrapMode>(mode);
  requestLayout();
}

void Flow::setHorizontalStyle(ChainStyle style) {
  flow().style[kHorizontal] = static_cast<constraint::ChainStyle>(style);
  requestLayout();
}

void Flow::setVerticalStyle(ChainStyle style) {
  flow().style[kVertical] = static_cast<constraint::ChainStyle>(style);
  requestLayout();
}

void Flow::setFirstHorizontalStyle(ChainStyle style) {
  flow().firstStyle[kHorizontal] = static_cast<constraint::ChainStyle>(style);
  requestLayout();
}

void Flow::setFirstVerticalStyle(ChainStyle style) {
  flow().firstStyle[kVertical] = static_cast<constraint::ChainStyle>(style);
  requestLayout();
}

void Flow::setLastHorizontalStyle(ChainStyle style) {
  flow().lastStyle[kHorizontal] = static_cast<constraint::ChainStyle>(style);
  requestLayout();
}

void Flow::setLastVerticalStyle(ChainStyle style) {
  flow().lastStyle[kVertical] = static_cast<constraint::ChainStyle>(style);
  requestLayout();
}

void Flow::setHorizontalBias(float bias) {
  flow().lineBias[kHorizontal] = bias;
  requestLayout();
}

void Flow::setVerticalBias(float bias) {
  flow().lineBias[kVertical] = bias;
  requestLayout();
}

void Flow::setFirstHorizontalBias(float bias) {
  flow().firstBias[kHorizontal] = bias;
  requestLayout();
}

void Flow::setFirstVerticalBias(float bias) {
  flow().firstBias[kVertical] = bias;
  requestLayout();
}

void Flow::setLastHorizontalBias(float bias) {
  flow().lastBias[kHorizontal] = bias;
  requestLayout();
}

void Flow::setLastVerticalBias(float bias) {
  flow().lastBias[kVertical] = bias;
  requestLayout();
}

void Flow::setHorizontalAlign(HorizontalAlign align) {
  flow().align[kHorizontal] = static_cast<constraint::Flow::Align>(align);
  requestLayout();
}

void Flow::setVerticalAlign(VerticalAlign align) {
  flow().align[kVertical] = static_cast<constraint::Flow::Align>(align);
  requestLayout();
}

void Flow::setHorizontalGap(int32_t gap) {
  flow().gap[kHorizontal] = gap;
  requestLayout();
}

void Flow::setVerticalGap(int32_t gap) {
  flow().gap[kVertical] = gap;
  requestLayout();
}

void Flow::setMaxElementsWrap(int32_t max) {
  flow().maxElements = max;
  requestLayout();
}

}  // namespace hydroid::view
