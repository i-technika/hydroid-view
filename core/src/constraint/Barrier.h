// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Barrier of ConstraintLayout 2.2.2.

#pragma once

#include "HelperWidget.h"

namespace hydroid::view::constraint {

// A line that is at the farthest of one side of its widgets.
class Barrier : public HelperWidget {
 public:
  enum class Side { Left, Right, Top, Bottom };

  Barrier* asBarrier() override { return this; }
  bool allowedInBarrier() const override { return true; }
  bool isResolved(size_t) const override { return resolved_; }

  // Of the position it has.
  size_t getOrientation() const {
    return side == Side::Left || side == Side::Right ? kHorizontal : kVertical;
  }
  // Tells its widgets that they are in one.
  void markWidgets();
  // Finds the position where those of all its widgets are known. Whether they are.
  bool resolve();

  void addToSolver(LinearSystem& system) override;

  std::unique_ptr<HelperWidget> makeSame() const override {
    auto same = std::make_unique<Barrier>();
    same->allowsGone = allowsGone;
    same->margin = margin;
    return same;
  }

  Side side = Side::Left;
  // Whether widgets that are gone count.
  bool allowsGone = true;
  int32_t margin = 0;

 private:
  bool counts(const ConstraintWidget& widget) const {
    return allowsGone || widget.allowedInBarrier();
  }
  ConstraintAnchor::Type anchorType() const;
  bool isStart() const { return side == Side::Left || side == Side::Top; }

  bool resolved_ = false;
};

}  // namespace hydroid::view::constraint
