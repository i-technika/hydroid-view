// Copyright (C) 2019 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, BasicMeasure of ConstraintLayout 2.2.2.

#pragma once

#include "ConstraintWidget.h"

namespace hydroid::view::constraint {

// What to measure a widget with, and what came of it.
struct Measure {
  enum class Strategy {
    // As large as its content, where it does not have a size of its own.
    SelfDimensions,
    // With the size the solver has given, where that is not what the view has already.
    TryGivenDimensions,
    // The same whatever the view has.
    UseGivenDimensions,
  };

  PerOrientation<Behaviour> behaviour{};
  PerOrientation<Int> size{};
  Strategy strategy = Strategy::SelfDimensions;

  PerOrientation<Int> measuredSize{};
  Int measuredBaseline;
  bool measuredNeedsSolverPass = false;
};

// Has the views measure themselves, which is the part of the layout.
class Measurer {
 public:
  virtual ~Measurer() = default;
  virtual void measure(ConstraintWidget& widget, Measure& measure) = 0;
  // All children have been measured once.
  virtual void didMeasures() = 0;
};

}  // namespace hydroid::view::constraint
