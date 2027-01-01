// Copyright (C) 2007 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, TableRow of AOSP's android17-qpr2-release.

#include "hydroid/view/TableRow.h"

#include <cstddef>

namespace hydroid::view {

TableRow::LayoutParams::LayoutParams(const view::LayoutParams& source)
    : LinearLayout::LayoutParams(source) {
  if (const auto* same = dynamic_cast<const LayoutParams*>(&source)) {
    column = same->column;
    span = same->span;
  }
}

std::shared_ptr<view::LayoutParams> TableRow::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>();
}

// Those Android makes here have a span of 0, with which the child is never laid out.
std::shared_ptr<view::LayoutParams> TableRow::generateLayoutParams(
    const std::shared_ptr<view::LayoutParams>& source) {
  return std::make_shared<LayoutParams>(*source);
}

bool TableRow::checkLayoutParams(const view::LayoutParams& params) const {
  return dynamic_cast<const LayoutParams*>(&params) != nullptr;
}

TableRow::LayoutParams& TableRow::paramsOf(const View& child) {
  return static_cast<LayoutParams&>(*child.getLayoutParams());
}

void TableRow::onViewAdded(View&) { mapped_ = false; }

void TableRow::onViewRemoved(View&) { mapped_ = false; }

void TableRow::onSetLayoutParams(View&) { mapped_ = false; }

const std::vector<int32_t>& TableRow::childOfColumn() const {
  if (mapped_) return childOfColumn_;
  childOfColumn_.clear();
  for (int32_t i = 0; i < getChildCount(); ++i) {
    const LayoutParams& params = paramsOf(*getChildAt(i));
    if (params.column > static_cast<int32_t>(childOfColumn_.size())) {
      childOfColumn_.resize(static_cast<size_t>(params.column), -1);
    }
    for (int32_t j = 0; j < params.span; ++j) childOfColumn_.push_back(i);
  }
  mapped_ = true;
  return childOfColumn_;
}

View* TableRow::getVirtualChildAt(int32_t index) const {
  const std::vector<int32_t>& children = childOfColumn();
  if (index < 0 || static_cast<size_t>(index) >= children.size()) return nullptr;
  return getChildAt(children[static_cast<size_t>(index)]);
}

int32_t TableRow::getVirtualChildCount() const {
  return static_cast<int32_t>(childOfColumn().size());
}

// These are asked of a child that has just been measured or laid out too, and may have gone to a
// parent of another kind in that. Android would fail for it.
const TableRow::LayoutParams* TableRow::paramsIfOwn(const View& child) {
  return dynamic_cast<const LayoutParams*>(child.getLayoutParams().get());
}

int32_t TableRow::getChildrenSkipCount(const View& child, int32_t) {
  const LayoutParams* params = paramsIfOwn(child);
  return params ? params->span - 1 : 0;
}

Int TableRow::getLocationOffset(const View& child) {
  const LayoutParams* params = paramsIfOwn(child);
  return params ? params->offset_ : Int(0);
}

Int TableRow::getNextLocationOffset(const View& child) {
  const LayoutParams* params = paramsIfOwn(child);
  return params ? params->unused_ : Int(0);
}

void TableRow::setColumnCollapsed(int32_t column, bool collapsed) {
  if (View* child = getVirtualChildAt(column)) {
    child->setVisibility(collapsed ? Visibility::Gone : Visibility::Visible);
  }
}

Int TableRow::columnWidth(int32_t column) const {
  const auto index = static_cast<size_t>(column);
  return index < columnWidths_.size() ? columnWidths_[index] : Int(0);
}

void TableRow::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  measureHorizontal(widthSpec, heightSpec);
}

void TableRow::onLayout(bool, Int left, Int top, Int right, Int bottom) {
  layoutHorizontal(right - left, bottom - top);
}

void TableRow::measureChildBeforeLayout(View& child, int32_t index, MeasureSpec widthSpec,
                                        Int totalWidth, MeasureSpec heightSpec, Int totalHeight) {
  LayoutParams& params = paramsOf(child);
  params.offset_ = 0;
  params.unused_ = 0;
  if (columnWidths_.empty()) {
    LinearLayout::measureChildBeforeLayout(child, index, widthSpec, totalWidth, heightSpec,
                                           totalHeight);
    return;
  }

  Int width;
  for (int32_t i = 0; i < params.span; ++i) width += columnWidth(index + i);

  // Only a gravity of its own lets the child have less than its columns.
  const bool hasGravity =
      params.gravity > 0 && (params.gravity & gravity::kRelativeHorizontalMask) != 0;
  child.measure(MeasureSpec(max(0, width - params.leftMargin - params.rightMargin),
                            hasGravity ? MeasureSpec::Mode::AtMost : MeasureSpec::Mode::Exactly),
                getChildMeasureSpec(heightSpec,
                                    getPaddingTop() + getPaddingBottom() + params.topMargin +
                                        params.bottomMargin + totalHeight,
                                    params.height));
  if (!hasGravity) return;

  params.unused_ = width - child.getMeasuredWidth();
  switch (gravity::getAbsolute(params.gravity, getLayoutDirection()) & gravity::kHorizontalMask) {
    case gravity::kRight: params.offset_ = params.unused_; break;
    case gravity::kCenterHorizontal: params.offset_ = params.unused_ / 2; break;
    default: break;
  }
}

std::vector<Int> TableRow::measureColumns(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  std::vector<Int> widths(static_cast<size_t>(getVirtualChildCount()));
  for (size_t i = 0; i < widths.size(); ++i) {
    View* child = getVirtualChildAt(static_cast<int32_t>(i));
    if (!child || child->getVisibility() == Visibility::Gone) continue;
    const LayoutParams& params = paramsOf(*child);
    // One in more columns takes what the others make of them.
    if (params.span != 1) continue;

    MeasureSpec spec = MeasureSpec::exactly(params.width);
    if (params.width == LayoutParams::kWrapContent) {
      spec = getChildMeasureSpec(widthSpec, 0, LayoutParams::kWrapContent);
    } else if (params.width == LayoutParams::kMatchParent) {
      spec = MeasureSpec::unspecified(heightSpec.size());
    }
    child->measure(spec, spec);
    widths[i] = child->getMeasuredWidth() + params.leftMargin + params.rightMargin;
  }
  return widths;
}

}  // namespace hydroid::view
