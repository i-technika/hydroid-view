// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, TableLayout of AOSP's android17-qpr2-release.

#pragma once

#include <map>
#include <vector>

#include "hydroid/view/LinearLayout.h"

namespace hydroid::view {

// As android.widget.TableLayout: a column of TableRows, whose columns are as wide in all of them,
// and of other views, which are as wide as the table.
class TableLayout : public LinearLayout {
 public:
  // The width is MATCH_PARENT, whatever is asked for.
  class LayoutParams : public LinearLayout::LayoutParams {
   public:
    LayoutParams() : LayoutParams(kMatchParent, kWrapContent) {}
    LayoutParams(int32_t, int32_t h, float share = 0)
        : LinearLayout::LayoutParams(kMatchParent, h, share) {}
    explicit LayoutParams(const view::LayoutParams& source) : LinearLayout::LayoutParams(source) {
      width = kMatchParent;
    }
  };

  TableLayout() { setOrientation(Orientation::Vertical); }

  // As in Android these two count from the next layout on, and do not request one.
  void setShrinkAllColumns(bool shrink) { shrinkAll_ = shrink; }
  bool isShrinkAllColumns() const { return shrinkAll_; }
  void setStretchAllColumns(bool stretch) { stretchAll_ = stretch; }
  bool isStretchAllColumns() const { return stretchAll_; }

  // A collapsed column is gone. One that shrinks or stretches does so for the columns to be as wide
  // as the table.
  void setColumnCollapsed(int32_t column, bool collapsed);
  bool isColumnCollapsed(int32_t column) const { return has(collapsed_, column); }
  void setColumnShrinkable(int32_t column, bool shrinkable);
  bool isColumnShrinkable(int32_t column) const { return shrinkAll_ || has(shrinkable_, column); }
  void setColumnStretchable(int32_t column, bool stretchable);
  bool isColumnStretchable(int32_t column) const {
    return stretchAll_ || has(stretchable_, column);
  }

  void requestLayout() override;
  void clearMeasureCache() override;

 protected:
  std::shared_ptr<view::LayoutParams> generateDefaultLayoutParams() override;
  std::shared_ptr<view::LayoutParams> generateLayoutParams(
      const std::shared_ptr<view::LayoutParams>& source) override;
  bool checkLayoutParams(const view::LayoutParams& params) const override;
  void onViewAdded(View& child) override;

  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override;
  void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override;
  void measureChildBeforeLayout(View& child, int32_t index, MeasureSpec widthSpec, Int totalWidth,
                                MeasureSpec heightSpec, Int totalHeight) override;

 private:
  // One that was set to false counts for the share of each, as in Android.
  using Columns = std::map<int32_t, bool>;

  static bool has(const Columns& columns, int32_t column);

  void requestRowsLayout();
  void forceRowsMeasure();
  void findLargestCells(MeasureSpec widthSpec, MeasureSpec heightSpec);
  void shrinkAndStretchColumns(MeasureSpec widthSpec);
  void addToColumns(const Columns& columns, bool all, Int space);

  Columns collapsed_, shrinkable_, stretchable_;
  bool shrinkAll_ = false;
  bool stretchAll_ = false;
  std::vector<Int> widths_;
  // During measure() and layout(), and after one that threw: some rows may be done for columns that
  // others do not have.
  bool rowsDiffer_ = false;
  bool requestingRows_ = false;
};

}  // namespace hydroid::view
