// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, WidgetContainer, ConstraintWidgetContainer,
// BasicMeasure and Optimizer of ConstraintLayout 2.2.2.

#pragma once

#include <vector>

#include "ConstraintWidget.h"
#include "LinearSystem.h"
#include "Measurer.h"

namespace hydroid::view::constraint {

// The widget of the layout itself, which finds the positions and sizes of those in it. It does not
// own them, and one that is destroyed leaves it.
//
// It has the optimizations that Android's has by default, and not those that are off there. There
// are no containers in containers: a ConstraintLayout in another one is solved on its own.
class ConstraintWidgetContainer : public ConstraintWidget {
 public:
  explicit ConstraintWidgetContainer(Measurer& widgetMeasurer) : measurer(widgetMeasurer) {}
  ~ConstraintWidgetContainer() override;

  ConstraintWidgetContainer* asContainer() override { return this; }

  // Takes it out of the container it is in, but does not reset it.
  void add(ConstraintWidget& widget);
  void removeAllChildren();
  // Takes the widget out and leaves it as it is.
  void forget(ConstraintWidget& widget);
  const std::vector<ConstraintWidget*>& getChildren() const { return children_; }

  // Measures the children and solves the layout, for its own behaviour and size.
  void measure(Int paddingX, Int paddingY);
  // The size was limited to what it had at the start of measure(), and is less than it needs.
  bool isMeasuredTooSmall(size_t orientation) const { return tooSmall_[orientation]; }

  // Measures a widget for what its connections say at this point.
  void measureChild(ConstraintWidget& widget);

  void addChain(ConstraintWidget& head, size_t orientation) {
    chains_[orientation].push_back(&head);
  }
  // Anchors with a final value that this one has to have in it, as it wraps its content.
  void addWrapVariables(size_t orientation, ConstraintAnchor& from, ConstraintAnchor& to);

  Measurer& measurer;
  Int paddingLeft;
  Int paddingTop;
  bool isRtl = false;

 private:
  void measureChildren();
  bool measureAgain(ConstraintWidget& widget, Measure::Strategy strategy);
  void solve(int pass, const PerOrientation<Int>& startSize);
  void layout(int pass);
  void solveOnce();
  void addChildrenToSolver();
  void checkMatchParent(ConstraintWidget& widget);

  std::vector<ConstraintWidget*> children_;
  LinearSystem system_;
  PerOrientation<std::vector<ConstraintWidget*>> chains_;
  PerOrientation<ConstraintAnchor*> wrapFrom_{};
  PerOrientation<ConstraintAnchor*> wrapTo_{};
  PerOrientation<bool> tooSmall_{};
};

}  // namespace hydroid::view::constraint
