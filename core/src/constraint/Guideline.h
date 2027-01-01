// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Guideline of ConstraintLayout 2.2.2.

#pragma once

#include "ConstraintWidget.h"

namespace hydroid::view::constraint {

// A line across the whole container, at a place that no other widget has a say in.
class Guideline : public ConstraintWidget {
 public:
  // Of the line: a vertical one has a horizontal position. One that is neither, as when nobody has
  // said, can not be connected to.
  static constexpr int32_t kHorizontalLine = 0;
  static constexpr int32_t kVerticalLine = 1;

  Guideline() { setOrientation(kHorizontalLine); }

  Guideline* asGuideline() override { return this; }
  ConstraintAnchor* getAnchor(ConstraintAnchor::Type type) override;
  bool allowedInBarrier() const override { return true; }
  bool isResolved(size_t) const override { return resolved_; }

  void setOrientation(int32_t orientation);
  int32_t getOrientation() const { return orientation_; }
  // From the start, from the end, or as a part of the size. The last one set counts, and what is
  // -1 or less is not set.
  void setBegin(int32_t value);
  void setEnd(int32_t value);
  void setPercent(float value);

  // Where it is, if that is known from the size of a container that is resolved.
  void resolve(const ConstraintWidgetContainer& container);

  void addToSolver(LinearSystem& system) override;
  void updateFromSolver(LinearSystem& system) override;

 private:
  size_t axis() const { return orientation_ == kHorizontalLine ? kVertical : kHorizontal; }

  int32_t orientation_ = kHorizontalLine;
  ConstraintAnchor* anchor_ = &top;
  int32_t begin_ = -1;
  int32_t end_ = -1;
  float percent_ = -1;
  bool resolved_ = false;
};

}  // namespace hydroid::view::constraint
