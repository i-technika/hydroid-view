// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintLayout of ConstraintLayout 2.2.2.

#pragma once

#include <cstdint>
#include <limits>
#include <memory>
#include <string>

#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

// As androidx.constraintlayout.widget.ConstraintLayout: each child says what its sides are
// connected to, which is a side of another child or of the layout.
class ConstraintLayout : public ViewGroup {
 public:
  enum class ChainStyle : int32_t { Spread = 0, SpreadInside = 1, Packed = 2 };
  // How large a child of size kMatchConstraint is.
  enum class MatchConstraint : int32_t { Spread = 0, Wrap = 1, Percent = 2 };
  // In which directions a child counts for the size of a layout that wraps its content.
  enum class WrapBehavior : int32_t {
    Included = 0,
    HorizontalOnly = 1,
    VerticalOnly = 2,
    Skipped = 3
  };

  class LayoutParams : public MarginLayoutParams {
   public:
    // A size: what the connections leave.
    static constexpr int32_t kMatchConstraint = 0;
    // The layout, as what a side is connected to.
    static constexpr int32_t kParentId = 0;
    static constexpr int32_t kUnset = -1;
    static constexpr int32_t kGoneUnset = std::numeric_limits<int32_t>::min();
    static constexpr int32_t kHorizontal = 0;
    static constexpr int32_t kVertical = 1;

    LayoutParams(int32_t w, int32_t h) : MarginLayoutParams(w, h) {}
    explicit LayoutParams(const view::LayoutParams& source);

    void resolveLayoutDirection(LayoutDirection direction) override;

    // The ids of what the sides are connected to. One about the start or the end takes the place
    // of all those about the left and the right.
    int32_t leftToLeft = kUnset;
    int32_t leftToRight = kUnset;
    int32_t rightToLeft = kUnset;
    int32_t rightToRight = kUnset;
    int32_t startToStart = kUnset;
    int32_t startToEnd = kUnset;
    int32_t endToStart = kUnset;
    int32_t endToEnd = kUnset;
    int32_t topToTop = kUnset;
    int32_t topToBottom = kUnset;
    int32_t bottomToTop = kUnset;
    int32_t bottomToBottom = kUnset;
    // Only to other children, and instead of the top and the bottom.
    int32_t baselineToBaseline = kUnset;
    int32_t baselineToTop = kUnset;
    int32_t baselineToBottom = kUnset;

    // Puts the center at an angle, clockwise from the top, and a distance from that of a child.
    int32_t circleConstraint = kUnset;
    int32_t circleRadius = 0;
    float circleAngle = 0;

    int32_t baselineMargin = 0;
    // The margins to a child that is gone, where those are not the same.
    int32_t goneLeftMargin = kGoneUnset;
    int32_t goneTopMargin = kGoneUnset;
    int32_t goneRightMargin = kGoneUnset;
    int32_t goneBottomMargin = kGoneUnset;
    int32_t goneStartMargin = kGoneUnset;
    int32_t goneEndMargin = kGoneUnset;
    int32_t goneBaselineMargin = kGoneUnset;

    // Where between two connections, from 0 to 1.
    float horizontalBias = 0.5f;
    float verticalBias = 0.5f;
    // "16:9", or "W,16:9" and "H,16:9" for the side that goes by the other one.
    std::string dimensionRatio;

    // Those of the first child of a chain are those of the chain.
    ChainStyle horizontalChainStyle = ChainStyle::Spread;
    ChainStyle verticalChainStyle = ChainStyle::Spread;
    float horizontalWeight = kUnset;
    float verticalWeight = kUnset;

    MatchConstraint matchConstraintDefaultWidth = MatchConstraint::Spread;
    MatchConstraint matchConstraintDefaultHeight = MatchConstraint::Spread;
    // No limit for 0.
    int32_t matchConstraintMinWidth = 0;
    int32_t matchConstraintMinHeight = 0;
    int32_t matchConstraintMaxWidth = 0;
    int32_t matchConstraintMaxHeight = 0;
    float matchConstraintPercentWidth = 1;
    float matchConstraintPercentHeight = 1;
    // Whether the connections limit a size of kWrapContent.
    bool constrainedWidth = false;
    bool constrainedHeight = false;
    WrapBehavior wrapBehaviorInParent = WrapBehavior::Included;

    // These make a line of the child, that others can be connected to (see Guideline). A vertical
    // one has a horizontal position, which is from the start unless guidelineUseRtl is off.
    int32_t orientation = kUnset;
    int32_t guideBegin = kUnset;
    int32_t guideEnd = kUnset;
    float guidePercent = kUnset;
    bool guidelineUseRtl = true;

   private:
    friend class ConstraintLayout;

    bool isGuideline() const {
      return guidePercent != kUnset || guideBegin != kUnset || guideEnd != kUnset;
    }

    // For the direction of the child.
    int32_t resolvedLeftToLeft_ = kUnset;
    int32_t resolvedLeftToRight_ = kUnset;
    int32_t resolvedRightToLeft_ = kUnset;
    int32_t resolvedRightToRight_ = kUnset;
    int32_t resolvedGoneLeftMargin_ = kGoneUnset;
    int32_t resolvedGoneRightMargin_ = kGoneUnset;
    float resolvedHorizontalBias_ = 0.5f;
    int32_t resolvedGuideBegin_ = kUnset;
    int32_t resolvedGuideEnd_ = kUnset;
    float resolvedGuidePercent_ = kUnset;
  };

  ConstraintLayout();
  ~ConstraintLayout() override;

  // With the padding. The setMinimumWidth() of any view has no effect here, as in Android.
  void setMinWidth(int32_t width);
  void setMinHeight(int32_t height);
  void setMaxWidth(int32_t width);
  void setMaxHeight(int32_t height);
  int32_t getMinWidth() const { return minWidth_; }
  int32_t getMinHeight() const { return minHeight_; }
  int32_t getMaxWidth() const { return maxWidth_; }
  int32_t getMaxHeight() const { return maxHeight_; }

  // The child with the id, or null.
  View* getViewById(int32_t id) const;

 protected:
  std::shared_ptr<view::LayoutParams> generateDefaultLayoutParams() override;
  std::shared_ptr<view::LayoutParams> generateLayoutParams(
      const std::shared_ptr<view::LayoutParams>& source) override;
  bool checkLayoutParams(const view::LayoutParams& params) const override;

  void onViewAdded(View& child) override;
  void onViewRemoved(View& child) override;

  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override;
  void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override;

 private:
  // What it keeps for the solver.
  class Solver;

  static LayoutParams& paramsOf(const View& child);

  int32_t minWidth_ = 0;
  int32_t minHeight_ = 0;
  int32_t maxWidth_ = std::numeric_limits<int32_t>::max();
  int32_t maxHeight_ = std::numeric_limits<int32_t>::max();
  std::unique_ptr<Solver> solver_;
  // It was measured again as the solver was running, and has no size for that yet.
  bool measuredMeanwhile_ = false;
};

}  // namespace hydroid::view
