// Copyright (C) 2021 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintHelper and Group of ConstraintLayout 2.2.2.

#pragma once

#include <cstdint>
#include <memory>
#include <vector>

#include "hydroid/view/View.h"

namespace hydroid::view {

namespace constraint {
class HelperWidget;
}

// As androidx.constraintlayout.widget.ConstraintHelper: a child of a ConstraintLayout that does
// something with other children of it. It shows nothing itself. There are no others than Barrier,
// Flow and Group, as what they do is up to the solver, which is not for use from outside.
class ConstraintHelper : public View {
 public:
  ~ConstraintHelper() override;

  // Its own id is left out.
  void setReferencedIds(const std::vector<int32_t>& ids);
  const std::vector<int32_t>& getReferencedIds() const { return ids_; }
  bool containsId(int32_t id) const;
  // By its id. One without, or with no parent, is not added.
  void addView(const View& view);
  // The index it had, or -1.
  int32_t removeView(const View& view);

 protected:
  void onMeasure(MeasureSpec, MeasureSpec) override { setMeasuredDimension(0, 0); }

  // Gives those it is about its own visibility.
  void applyVisibility();

  // It is in a layout that is about to be measured for the first time since.
  virtual void onAttached() {}
  // The layout is about to be solved, after a change.
  virtual void updatePreLayout(bool /*isRtl*/) {}
  // Instead of measure(). The widget is in the layout.
  virtual void measureWidget(MeasureSpec widthSpec, MeasureSpec heightSpec) {
    measure(widthSpec, heightSpec);
  }

  // Its layout has it as well, as this may be destroyed while that is being solved. One that leaves
  // then gets another.
  std::shared_ptr<constraint::HelperWidget> widget_;

 private:
  friend class Barrier;
  friend class ConstraintLayout;
  friend class Flow;
  friend class Group;

  // Null for one that does not take part in the layout.
  explicit ConstraintHelper(std::unique_ptr<constraint::HelperWidget> widget);

  void addId(int32_t id);

  std::vector<int32_t> ids_;
  // There while applyVisibility() runs, and goes with this.
  std::shared_ptr<bool> applying_;
};

// As androidx.constraintlayout.widget.Group: those it is about have its visibility.
class Group : public ConstraintHelper {
 public:
  Group();

  void setVisibility(Visibility visibility) override;

 protected:
  void onAttached() override { applyVisibility(); }
};

}  // namespace hydroid::view
