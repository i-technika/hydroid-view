// Copyright (C) 2007 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, TableRow of AOSP's android17-qpr2-release.

#pragma once

#include <vector>

#include "hydroid/view/LinearLayout.h"

namespace hydroid::view {

// As android.widget.TableRow: a row of a TableLayout, which gives its columns their widths. In any
// other group it is a horizontal LinearLayout.
class TableRow : public LinearLayout {
 public:
  // The width is MATCH_PARENT and the height WRAP_CONTENT where the params say nothing else.
  class LayoutParams : public LinearLayout::LayoutParams {
   public:
    LayoutParams() : LayoutParams(kMatchParent, kWrapContent) {}
    LayoutParams(int32_t w, int32_t h, float share = 0) : LinearLayout::LayoutParams(w, h, share) {}
    explicit LayoutParams(const view::LayoutParams& source);

    // The one after that of the child before where it is below that.
    int32_t column = -1;
    // How many columns the child takes.
    int32_t span = 1;

   private:
    friend class TableRow;

    // How far the child is from the start of its columns, and how much of them it leaves.
    Int offset_, unused_;
  };

  // Makes a child gone, or visible again. For the TableLayout.
  void setColumnCollapsed(int32_t column, bool collapsed);
  // How wide the children in each column want to be. For the TableLayout.
  std::vector<Int> measureColumns(MeasureSpec widthSpec, MeasureSpec heightSpec);
  // How wide the columns are to be, where the row is in a TableLayout.
  void setColumnWidths(const std::vector<Int>& widths) { columnWidths_ = widths; }

 protected:
  std::shared_ptr<view::LayoutParams> generateDefaultLayoutParams() override;
  std::shared_ptr<view::LayoutParams> generateLayoutParams(
      const std::shared_ptr<view::LayoutParams>& source) override;
  bool checkLayoutParams(const view::LayoutParams& params) const override;
  void onViewAdded(View& child) override;
  void onViewRemoved(View& child) override;
  void onSetLayoutParams(View& child) override;

  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override;
  void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override;

  View* getVirtualChildAt(int32_t index) const override;
  int32_t getVirtualChildCount() const override;
  Int measureNullChild(int32_t index) override { return columnWidth(index); }
  int32_t getChildrenSkipCount(const View& child, int32_t index) override;
  void measureChildBeforeLayout(View& child, int32_t index, MeasureSpec widthSpec, Int totalWidth,
                                MeasureSpec heightSpec, Int totalHeight) override;
  Int getLocationOffset(const View& child) override;
  Int getNextLocationOffset(const View& child) override;

 private:
  static LayoutParams& paramsOf(const View& child);
  static const LayoutParams* paramsIfOwn(const View& child);

  const std::vector<int32_t>& childOfColumn() const;
  Int columnWidth(int32_t column) const;

  // The index of the child in each column, or -1. Of the children there are now where it is mapped.
  mutable std::vector<int32_t> childOfColumn_;
  mutable bool mapped_ = false;
  std::vector<Int> columnWidths_;
};

}  // namespace hydroid::view
