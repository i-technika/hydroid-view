// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, FrameLayout of AOSP's android17-qpr2-release.

#pragma once

#include <vector>

#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

// As android.widget.FrameLayout: each child on its own, where its gravity puts it.
class FrameLayout : public ViewGroup {
 public:
  class LayoutParams : public MarginLayoutParams {
   public:
    // TOP and START.
    static constexpr int32_t kUnspecifiedGravity = -1;

    LayoutParams(int32_t w, int32_t h, int32_t g = kUnspecifiedGravity)
        : MarginLayoutParams(w, h), gravity(g) {}
    explicit LayoutParams(const view::LayoutParams& source);

    int32_t gravity = kUnspecifiedGravity;
  };

  // Measures the children that are GONE as well.
  void setMeasureAllChildren(bool measureAll) { measureAllChildren_ = measureAll; }
  bool getMeasureAllChildren() const { return measureAllChildren_; }

 protected:
  std::shared_ptr<view::LayoutParams> generateDefaultLayoutParams() override;
  std::shared_ptr<view::LayoutParams> generateLayoutParams(
      const std::shared_ptr<view::LayoutParams>& source) override;
  bool checkLayoutParams(const view::LayoutParams& params) const override;

  void onViewRemoved(View& child) override;

  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override;
  void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override;

 private:
  bool measureAllChildren_ = false;
  // Those that onMeasure measures again. Null for one that has left since.
  std::vector<View*> matchParentChildren_;
};

}  // namespace hydroid::view
