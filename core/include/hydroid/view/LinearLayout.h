// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, LinearLayout of AOSP's android17-qpr2-release.

#pragma once

#include <array>
#include <vector>

#include "hydroid/view/Gravity.h"
#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

// As android.widget.LinearLayout, for an app that targets the current API level.
class LinearLayout : public ViewGroup {
 public:
  enum class Orientation : int32_t { Horizontal = 0, Vertical = 1 };

  // Flags for setShowDividers.
  static constexpr int32_t kShowDividerNone = 0;
  static constexpr int32_t kShowDividerBeginning = 1;
  static constexpr int32_t kShowDividerMiddle = 2;
  static constexpr int32_t kShowDividerEnd = 4;

  class LayoutParams : public MarginLayoutParams {
   public:
    // The gravity of the layout.
    static constexpr int32_t kUnspecifiedGravity = -1;

    LayoutParams(int32_t w, int32_t h, float share = 0) : MarginLayoutParams(w, h), weight(share) {}
    explicit LayoutParams(const view::LayoutParams& source);

    float weight = 0;
    int32_t gravity = kUnspecifiedGravity;
  };

  void setOrientation(Orientation orientation);
  Orientation getOrientation() const { return orientation_; }
  void setGravity(int32_t gravity);
  int32_t getGravity() const { return gravity_; }
  void setWeightSum(float weightSum) { weightSum_ = weightSum > 0 ? weightSum : 0; }
  float getWeightSum() const { return weightSum_; }
  void setBaselineAligned(bool aligned) { baselineAligned_ = aligned; }
  bool isBaselineAligned() const { return baselineAligned_; }
  // None with -1, which Android starts with but does not take here.
  void setBaselineAlignedChildIndex(int32_t index);
  int32_t getBaselineAlignedChildIndex() const { return baselineAlignedChildIndex_; }
  void setMeasureWithLargestChildEnabled(bool enabled) { useLargestChild_ = enabled; }
  bool isMeasureWithLargestChildEnabled() const { return useLargestChild_; }
  void setShowDividers(int32_t showDividers);
  int32_t getShowDividers() const { return showDividers_; }
  // The size of the divider's drawable, which the platform draws.
  void setDividerSize(int32_t width, int32_t height);

  int32_t getBaseline() override;

 protected:
  std::shared_ptr<view::LayoutParams> generateDefaultLayoutParams() override;
  std::shared_ptr<view::LayoutParams> generateLayoutParams(
      const std::shared_ptr<view::LayoutParams>& source) override;
  bool checkLayoutParams(const view::LayoutParams& params) const override;

  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override;
  void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override;
  void onRtlPropertiesChanged(LayoutDirection direction) override;

  // What a table's row lays out differently: columns with no child, which are null, and children
  // that take more than one column or are not at the start of theirs.
  virtual View* getVirtualChildAt(int32_t index) const { return getChildAt(index); }
  virtual int32_t getVirtualChildCount() const { return getChildCount(); }
  virtual Int measureNullChild(int32_t /*index*/) { return 0; }
  virtual int32_t getChildrenSkipCount(const View& /*child*/, int32_t /*index*/) { return 0; }
  virtual void measureChildBeforeLayout(View& child, int32_t index, MeasureSpec widthSpec,
                                        Int totalWidth, MeasureSpec heightSpec, Int totalHeight);
  virtual Int getLocationOffset(const View& /*child*/) { return 0; }
  virtual Int getNextLocationOffset(const View& /*child*/) { return 0; }

  // For a table and its rows, which have one way to go whatever the orientation is.
  void measureVertical(MeasureSpec widthSpec, MeasureSpec heightSpec);
  void measureHorizontal(MeasureSpec widthSpec, MeasureSpec heightSpec);
  void layoutVertical(Int width, Int height);
  void layoutHorizontal(Int width, Int height);

 private:
  static LayoutParams& paramsOf(const View& child);

  void forceUniformWidth(MeasureSpec heightSpec);
  void forceUniformHeight(MeasureSpec widthSpec);

  bool hasDividerBeforeChildAt(int32_t index) const;
  // By virtual index: for layout(), as a child that leaves in that changes the indexes.
  std::vector<View*> getVirtualChildren() const;
  // Before each child, or after each one, where they go from right to left.
  std::vector<bool> findDividers(bool after) const;
  // What getChildrenSkipCount() and the others say of each child before any is laid out. One may
  // have other params, or be in another group, after its own layout or that of another.
  struct Step {
    int32_t skipped = 0;
    Int offset = 0;
    Int nextOffset = 0;
  };
  std::vector<Step> findSteps();
  void resetBaselines();
  void addBaseline(View& child, const LayoutParams& params, Int childHeight);
  Int heightOfBaselines() const;

  Orientation orientation_ = Orientation::Horizontal;
  int32_t gravity_ = gravity::kStart | gravity::kTop;
  float weightSum_ = -1;
  bool baselineAligned_ = true;
  int32_t baselineAlignedChildIndex_ = -1;
  bool useLargestChild_ = false;
  int32_t showDividers_ = kShowDividerNone;
  Int dividerWidth_, dividerHeight_;

  Int totalLength_;
  Int baselineChildTop_;
  // By vertical gravity: CENTER_VERTICAL, TOP, BOTTOM, FILL_VERTICAL. -1 where there is none.
  std::array<Int, 4> maxAscent_{{-1, -1, -1, -1}};
  std::array<Int, 4> maxDescent_{{-1, -1, -1, -1}};
  int32_t lastDirection_ = -1;
};

}  // namespace hydroid::view
