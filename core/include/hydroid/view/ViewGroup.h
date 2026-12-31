// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ViewGroup of AOSP's android17-qpr2-release.

#pragma once

#include <cstdint>
#include <memory>
#include <vector>

#include "hydroid/view/View.h"

namespace hydroid::view {

// A view with children, as android.view.ViewGroup. It does not own them (see View).
class ViewGroup : public View {
 public:
  ~ViewGroup() override;

  int32_t getChildCount() const { return static_cast<int32_t>(children_.size()); }
  // Null where there is none.
  View* getChildAt(int32_t index) const;
  int32_t indexOfChild(const View* child) const;

  // At the end where `index` is below 0. A child with no params gets the group's default ones, and
  // params of another kind are made into the group's. Throws for a child that has a parent, or that
  // this group is in.
  void addView(View* child, int32_t index = -1);
  void addView(View* child, int32_t index, std::shared_ptr<LayoutParams> params);
  void removeView(View* child);

  bool resolveRtlPropertiesIfNeeded() override;
  void resetRtlProperties() override;

  // The spec for a child that asks for `dimension` of a parent which has `spec` and `padding`.
  static MeasureSpec getChildMeasureSpec(MeasureSpec spec, Int padding, int32_t dimension);

 protected:
  View* findViewTraversal(int32_t id) override;

  virtual std::shared_ptr<LayoutParams> generateDefaultLayoutParams();
  // The group's kind of params with what it can take from `source`.
  virtual std::shared_ptr<LayoutParams> generateLayoutParams(
      const std::shared_ptr<LayoutParams>& source);
  virtual bool checkLayoutParams(const LayoutParams&) const { return true; }

  // For a group that keeps something it has found out about its children.
  virtual void onViewAdded(View& /*child*/) {}
  // The child may be on its way to be destroyed, and is no more than a View then.
  virtual void onViewRemoved(View& /*child*/) {}
  // A child has other params, or the same after a change to them.
  virtual void onSetLayoutParams(View& /*child*/) {}
  // A child is gone now, or was until now.
  virtual void onChildGoneChanged(View& /*child*/) {}

  void measureChildren(MeasureSpec widthSpec, MeasureSpec heightSpec);
  void measureChild(View& child, MeasureSpec widthSpec, MeasureSpec heightSpec);
  void measureChildWithMargins(View& child, MeasureSpec widthSpec, Int widthUsed,
                               MeasureSpec heightSpec, Int heightUsed);

 private:
  friend class View;

  void addNewView(View& view, int32_t index, std::shared_ptr<LayoutParams> params);
  void detach(size_t index);
  static void keepDirection(View& view);

  std::vector<View*> children_;
};

}  // namespace hydroid::view
