// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Barrier of ConstraintLayout 2.2.2.

#include "Barrier.h"

#include <algorithm>

#include "ConstraintWidgetContainer.h"

namespace hydroid::view::constraint {

ConstraintAnchor::Type Barrier::anchorType() const {
  switch (side) {
    case Side::Left: return ConstraintAnchor::Type::Left;
    case Side::Right: return ConstraintAnchor::Type::Right;
    case Side::Top: return ConstraintAnchor::Type::Top;
    case Side::Bottom: break;
  }
  return ConstraintAnchor::Type::Bottom;
}

void Barrier::markWidgets() {
  for (ConstraintWidget* widget : widgets) {
    if (counts(*widget)) widget->inBarrier[getOrientation()] = true;
  }
}

bool Barrier::resolve() {
  const size_t orientation = getOrientation();
  if (widgets.empty()) return false;
  bool found = false;
  Int value;
  for (ConstraintWidget* widget : widgets) {
    if (!counts(*widget)) continue;
    if (!widget->isResolved(orientation)) return false;
    // Android has a NullPointerException for a guideline that is a line of the other orientation.
    const ConstraintAnchor* anchor = widget->getAnchor(anchorType());
    if (!anchor) continue;
    const Int widgetValue = anchor->getFinalValue();
    if (!found) {
      value = widgetValue;
    } else {
      value = isStart() ? min(value, widgetValue) : max(value, widgetValue);
    }
    found = true;
  }
  value += margin;
  setFinalFrame(orientation, value, value);
  resolved_ = true;
  return true;
}

void Barrier::addToSolver(LinearSystem& system) {
  for (ConstraintAnchor* anchor : {&left, &right, &top, &bottom, &baseline, &center}) {
    system.createObjectVariable(anchor);
  }
  const size_t orientation = getOrientation();
  SolverVariable* const from = &begin(orientation).solverVariable;
  SolverVariable* const to = &end(orientation).solverVariable;
  if (resolved_ || resolve()) {
    resolved_ = false;
    system.addEquality(from, position[orientation]);
    system.addEquality(to, position[orientation]);
    return;
  }

  const bool hasMatchConstraint =
      std::any_of(widgets.begin(), widgets.end(), [&](ConstraintWidget* widget) {
        const bool horizontal = orientation == kHorizontal;
        return counts(*widget) && widget->behaviour[orientation] == Behaviour::MatchConstraint &&
               (horizontal ? widget->left : widget->top).isConnected() &&
               (horizontal ? widget->right : widget->bottom).isConnected();
      });
  const bool hasCenteredDependents =
      begin(orientation).hasCenteredDependents() || end(orientation).hasCenteredDependents();
  const int32_t strength =
      !hasMatchConstraint && hasCenteredDependents ? Strength::kEquality : Strength::kHighest;
  SolverVariable* const own = isStart() ? from : to;
  for (ConstraintWidget* widget : widgets) {
    if (!counts(*widget)) continue;
    ConstraintAnchor& anchor = isStart() ? widget->begin(orientation) : widget->end(orientation);
    SolverVariable* const target = system.createObjectVariable(&anchor);
    Int widgetMargin;
    if (anchor.getTarget() && &anchor.getTarget()->owner == this) widgetMargin = anchor.margin;
    if (isStart()) {
      system.addLowerThan(own, target, margin - widgetMargin, Strength::kFixed);
    } else {
      system.addGreaterThan(own, target, margin + widgetMargin, Strength::kFixed);
    }
    system.addEquality(own, target, margin + widgetMargin, strength);
  }

  if (!parent) return;
  SolverVariable* const parentFrom = &parent->begin(orientation).solverVariable;
  SolverVariable* const parentTo = &parent->end(orientation).solverVariable;
  system.addEquality(isStart() ? to : from, own, 0, Strength::kFixed);
  system.addEquality(from, isStart() ? parentTo : parentFrom, 0, Strength::kHighest);
  system.addEquality(from, isStart() ? parentFrom : parentTo, 0, Strength::kNone);
}

}  // namespace hydroid::view::constraint
