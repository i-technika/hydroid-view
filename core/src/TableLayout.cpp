// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, TableLayout of AOSP's android17-qpr2-release.

#include "hydroid/view/TableLayout.h"

#include <cstddef>
#include <utility>

#include "hydroid/view/TableRow.h"

namespace hydroid::view {

std::shared_ptr<view::LayoutParams> TableLayout::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>();
}

std::shared_ptr<view::LayoutParams> TableLayout::generateLayoutParams(
    const std::shared_ptr<view::LayoutParams>& source) {
  return std::make_shared<LayoutParams>(*source);
}

bool TableLayout::checkLayoutParams(const view::LayoutParams& params) const {
  return dynamic_cast<const LayoutParams*>(&params) != nullptr;
}

bool TableLayout::has(const Columns& columns, int32_t column) {
  const auto found = columns.find(column);
  return found != columns.end() && found->second;
}

void TableLayout::setColumnCollapsed(int32_t column, bool collapsed) {
  collapsed_[column] = collapsed;
  for (int32_t i = 0; i < getChildCount(); ++i) {
    if (auto* row = dynamic_cast<TableRow*>(getChildAt(i))) {
      row->setColumnCollapsed(column, collapsed);
    }
  }
  requestRowsLayout();
}

void TableLayout::setColumnShrinkable(int32_t column, bool shrinkable) {
  shrinkable_[column] = shrinkable;
  requestRowsLayout();
}

void TableLayout::setColumnStretchable(int32_t column, bool stretchable) {
  stretchable_[column] = stretchable;
  requestRowsLayout();
}

void TableLayout::onViewAdded(View& child) {
  LinearLayout::onViewAdded(child);
  if (auto* row = dynamic_cast<TableRow*>(&child)) {
    for (const auto& [column, collapsed] : collapsed_) {
      if (collapsed) row->setColumnCollapsed(column, true);
    }
  }
  requestRowsLayout();
}

void TableLayout::requestRowsLayout() {
  {
    // Each request has the table clear the caches of all its rows, for which once is enough.
    struct Requesting {
      explicit Requesting(bool& flag) : flag_(flag), before_(std::exchange(flag, true)) {}
      ~Requesting() { flag_ = before_; }
      bool& flag_;
      const bool before_;
    } const requesting(requestingRows_);
    for (int32_t i = 0; i < getChildCount(); ++i) getChildAt(i)->requestLayout();
  }
  clearMeasureCache();
}

void TableLayout::requestLayout() {
  // A change in one row may be one of the columns, and so of all rows.
  // Not of those in a table that is one of the rows: as that has a request then, its own requests
  // end there, and until the next layout a cell of it that grows does not move those in its other
  // rows. It is so in Android.
  for (int32_t i = 0; i < getChildCount(); ++i) getChildAt(i)->forceLayout();
  LinearLayout::requestLayout();
}

// Android has a layout requested for the rows here. A request in them would not get to the table
// then, which may have none, and be lost if it comes before layout().
void TableLayout::forceRowsMeasure() {
  for (int32_t i = 0; i < getChildCount(); ++i) {
    View* row = getChildAt(i);
    if (!dynamic_cast<const TableRow*>(row)) continue;
    row->measureCache_.clear();
    row->forceMeasure_ = true;
  }
}

void TableLayout::clearMeasureCache() {
  for (int32_t i = 0; !requestingRows_ && i < getChildCount(); ++i) {
    getChildAt(i)->clearMeasureCache();
  }
  LinearLayout::clearMeasureCache();
}

void TableLayout::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  if (rowsDiffer_) forceRowsMeasure();
  rowsDiffer_ = true;
  findLargestCells(widthSpec, heightSpec);
  shrinkAndStretchColumns(widthSpec);
  measureVertical(widthSpec, heightSpec);
  rowsDiffer_ = false;
}

void TableLayout::onLayout(bool, Int left, Int top, Int right, Int bottom) {
  rowsDiffer_ = true;
  layoutVertical(right - left, bottom - top);
  rowsDiffer_ = false;
}

void TableLayout::measureChildBeforeLayout(View& child, int32_t index, MeasureSpec widthSpec,
                                           Int totalWidth, MeasureSpec heightSpec,
                                           Int totalHeight) {
  if (auto* row = dynamic_cast<TableRow*>(&child)) row->setColumnWidths(widths_);
  LinearLayout::measureChildBeforeLayout(child, index, widthSpec, totalWidth, heightSpec,
                                         totalHeight);
}

void TableLayout::findLargestCells(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  widths_.clear();
  for (int32_t i = 0; i < getChildCount(); ++i) {
    auto* row = dynamic_cast<TableRow*>(getChildAt(i));
    if (!row || row->getVisibility() == Visibility::Gone) continue;
    row->getLayoutParams()->height = LayoutParams::kWrapContent;

    const std::vector<Int> widths = row->measureColumns(widthSpec, heightSpec);
    for (size_t j = 0; j < widths.size(); ++j) {
      if (j < widths_.size()) {
        widths_[j] = max(widths_[j], widths[j]);
      } else {
        widths_.push_back(widths[j]);
      }
    }
  }
}

void TableLayout::shrinkAndStretchColumns(MeasureSpec widthSpec) {
  if (widths_.empty()) return;
  Int total;
  for (const Int width : widths_) total += width;

  const Int size = widthSpec.size() - getPaddingLeft() - getPaddingRight();
  if (total > size && (shrinkAll_ || !shrinkable_.empty())) {
    addToColumns(shrinkable_, shrinkAll_, size - total);
  } else if (total < size && (stretchAll_ || !stretchable_.empty())) {
    addToColumns(stretchable_, stretchAll_, size - total);
  }
}

void TableLayout::addToColumns(const Columns& columns, bool all, Int space) {
  forceRowsMeasure();

  if (all) {
    const Int share = space / static_cast<int32_t>(widths_.size());
    for (Int& width : widths_) width += share;
    return;
  }

  const auto count = static_cast<int32_t>(columns.size());
  Int share = space / count;
  int32_t missing = 0;
  const auto forEach = [&](auto&& apply) {
    for (const auto& [column, enabled] : columns) {
      // A column below 0, which Android would fail for, is one the table does not have.
      const bool exists = column >= 0 && static_cast<size_t>(column) < widths_.size();
      if (enabled) apply(exists ? &widths_[static_cast<size_t>(column)] : nullptr);
    }
  };
  forEach([&](Int* width) {
    if (width) {
      *width += share;
    } else {
      ++missing;
    }
  });
  if (missing == 0 || missing == count) return;

  // What those that the table does not have would take.
  share = missing * share / (count - missing);
  forEach([&](Int* width) {
    if (width) *width = share > *width ? Int(0) : *width + share;
  });
}

}  // namespace hydroid::view
