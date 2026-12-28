// Copyright (C) 2019 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, VirtualLayout of ConstraintLayout 2.2.2.

#pragma once

#include "HelperWidget.h"
#include "Measurer.h"

namespace hydroid::view::constraint {

// A helper that places its widgets itself, as a group would its children.
class VirtualLayout : public HelperWidget {
 public:
  VirtualLayout* asVirtualLayout() override { return this; }

  void updateConstraints() override {
    for (ConstraintWidget* widget : widgets) widget->inVirtualLayout = true;
  }

  // Finds the measured size.
  virtual void measure(MeasureSpec widthSpec, MeasureSpec heightSpec) = 0;
  Int getMeasuredWidth() const { return measuredSize_[kHorizontal]; }
  Int getMeasuredHeight() const { return measuredSize_[kVertical]; }
  // Whether the container has to be solved again after that.
  bool needsSolverPass() const { return needsSolverPass_; }

  // Those of the start and the end take the place of the left and the right one, by applyRtl().
  void setPaddingLeft(Int value) { paddingLeft_ = value; }
  void setPaddingRight(Int value) { paddingRight_ = value; }
  void setPaddingTop(Int value) { paddingTop_ = value; }
  void setPaddingBottom(Int value) { paddingBottom_ = value; }
  void setPaddingStart(Int value);
  void setPaddingEnd(Int value) { paddingEnd_ = value; }
  void applyRtl(bool isRtl);

 protected:
  // Those of the widgets, as they wrap their content.
  bool measureChildren();
  void measureWidget(ConstraintWidget& widget, Behaviour horizontal, Int width, Behaviour vertical,
                     Int height);

  PerOrientation<Int> measuredSize_{};
  bool needsSolverPass_ = false;
  Int paddingLeft_, paddingTop_, paddingRight_, paddingBottom_;

 private:
  Int paddingStart_, paddingEnd_;
};

}  // namespace hydroid::view::constraint
