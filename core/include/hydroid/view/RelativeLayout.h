// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, RelativeLayout of AOSP's android17-qpr2-release.

#pragma once

#include <array>
#include <vector>

#include "hydroid/view/Gravity.h"
#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

// As android.widget.RelativeLayout, for an app that targets the current API level.
class RelativeLayout : public ViewGroup {
 public:
  // The rules of a child: about another child, by its id, or about the layout.
  enum Rule : uint32_t {
    kLeftOf,
    kRightOf,
    kAbove,
    kBelow,
    kAlignBaseline,
    kAlignLeft,
    kAlignTop,
    kAlignRight,
    kAlignBottom,
    kAlignParentLeft,
    kAlignParentTop,
    kAlignParentRight,
    kAlignParentBottom,
    kCenterInParent,
    kCenterHorizontal,
    kCenterVertical,
    kStartOf,
    kEndOf,
    kAlignStart,
    kAlignEnd,
    kAlignParentStart,
    kAlignParentEnd
  };
  static constexpr int32_t kRuleCount = 22;
  // The subject of a rule about the layout.
  static constexpr int32_t kTrue = -1;

  using Rules = std::array<int32_t, kRuleCount>;

  class LayoutParams : public MarginLayoutParams {
   public:
    LayoutParams(int32_t w, int32_t h) : MarginLayoutParams(w, h) {}
    explicit LayoutParams(const view::LayoutParams& source);

    // `subject` is an id, or kTrue. 0 is no rule.
    void addRule(Rule rule, int32_t subject = kTrue);
    void removeRule(Rule rule) { addRule(rule, 0); }
    // For a rule about the start or the end this is 0 once the direction is resolved.
    int32_t getRule(Rule rule) const { return rules_[rule]; }

    void resolveLayoutDirection(LayoutDirection direction) override;

    // Whether the layout takes the place of a child that is not there.
    bool alignWithParent = false;

   private:
    friend class RelativeLayout;

    bool hasRelativeRules() const;
    void resolveRules(LayoutDirection direction);
    const Rules& getRules(LayoutDirection direction) {
      resolveLayoutDirection(direction);
      return rules_;
    }

    Rules rules_{};
    // Those that were set, of which rules_ has the start and the end resolved.
    Rules initialRules_{};
    bool rulesChanged_ = false;
    bool needsLayoutResolution_ = false;
    Int left_, top_, right_, bottom_;
  };

  void setGravity(int32_t gravity);
  int32_t getGravity() const { return gravity_; }
  // The id of a child the gravity does not move.
  void setIgnoreGravity(int32_t id) { ignoreGravity_ = id; }
  int32_t getIgnoreGravity() const { return ignoreGravity_; }

  int32_t getBaseline() override;
  void requestLayout() override;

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
  static LayoutParams& paramsOf(const View& child);

  std::vector<View*> sortChildren(const Rule* rules, size_t ruleCount) const;
  View* findKeyChild(int32_t id) const;
  View* getRelatedView(const Rules& rules, Rule relation) const;
  const LayoutParams* getRelatedViewParams(const Rules& rules, Rule relation) const;
  Int getRelatedViewBaselineOffset(const Rules& rules) const;

  MeasureSpec getChildMeasureSpec(Int childStart, Int childEnd, int32_t childSize, Int startMargin,
                                  Int endMargin, Int startPadding, Int endPadding,
                                  Int mySize) const;
  void measureChildAt(View& child, const LayoutParams& params, Int myWidth, Int myHeight);
  void measureChildHorizontal(View& child, const LayoutParams& params, Int myWidth, Int myHeight);
  bool positionChildHorizontal(View& child, LayoutParams& params, Int myWidth, bool wrapContent);
  bool positionChildVertical(View& child, LayoutParams& params, Int myHeight, bool wrapContent);
  void positionAtEdge(View& child, LayoutParams& params, Int myWidth);
  void applyHorizontalSizeRules(LayoutParams& params, Int myWidth, const Rules& rules);
  void applyVerticalSizeRules(LayoutParams& params, Int myHeight, Int myBaseline);

  int32_t gravity_ = gravity::kStart | gravity::kTop;
  int32_t ignoreGravity_ = kNoId;
  View* baselineView_ = nullptr;
  bool dirtyHierarchy_ = false;
  // Null for one that has left since they were sorted.
  std::vector<View*> sortedHorizontalChildren_;
  std::vector<View*> sortedVerticalChildren_;
};

}  // namespace hydroid::view
