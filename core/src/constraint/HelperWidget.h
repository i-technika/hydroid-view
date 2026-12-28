// Copyright (C) 2021 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, HelperWidget of ConstraintLayout 2.2.2.

#pragma once

#include <memory>
#include <vector>

#include "ConstraintWidget.h"

namespace hydroid::view::constraint {

// A widget that does something with others of its container.
class HelperWidget : public ConstraintWidget {
 public:
  void add(ConstraintWidget* widget) {
    if (widget && widget != this) widgets.push_back(widget);
  }
  // The others are all in `widgets`, and the container is about to be solved.
  virtual void updateConstraints() {}
  // Another one with what the app has set on this one.
  virtual std::unique_ptr<HelperWidget> makeSame() const = 0;

  // The layout fills it anew before it solves anything after one of these has left it.
  std::vector<ConstraintWidget*> widgets;
};

}  // namespace hydroid::view::constraint
