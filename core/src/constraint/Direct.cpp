// Copyright (C) 2020 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Direct of ConstraintLayout 2.2.2.

#include "Direct.h"

#include "Barrier.h"
#include "FloatMath.h"
#include "Guideline.h"

namespace hydroid::view::constraint {
namespace {

class DirectSolver {
 public:
  explicit DirectSolver(ConstraintWidgetContainer& container) : container_(container) {}

  void solve();

 private:
  void solveOrientation(size_t orientation);
  // Goes on from a widget that has a final position to those connected to it.
  void visit(ConstraintWidget& widget, size_t orientation);
  void visitDependent(ConstraintAnchor& dependent, size_t orientation, Int targetValue);
  void visitBaselineDependent(ConstraintAnchor& dependent, Int targetValue);
  void center(ConstraintWidget& widget, size_t orientation);
  void matchConstraint(ConstraintWidget& widget, size_t orientation);
  void finish(ConstraintWidget& widget, size_t orientation, Int from, Int to) {
    widget.setFinalFrame(orientation, from, to);
    visit(widget, orientation);
  }

  // Whether the size it has does not depend on what the solver finds, after it has been measured
  // where it could be.
  bool measureIfPossible(ConstraintWidget& widget);
  static bool canMeasure(const ConstraintWidget& widget);

  ConstraintWidgetContainer& container_;
};

ConstraintAnchor& fromAnchor(ConstraintWidget& widget, size_t orientation) {
  return orientation == kHorizontal ? widget.left : widget.top;
}

ConstraintAnchor& toAnchor(ConstraintWidget& widget, size_t orientation) {
  return orientation == kHorizontal ? widget.right : widget.bottom;
}

// The one of a guideline that is a line of the other orientation is none of its.
bool isGuidelineFor(ConstraintWidget& widget, size_t orientation) {
  Guideline* guideline = widget.asGuideline();
  return guideline &&
         guideline->getOrientation() ==
             (orientation == kHorizontal ? Guideline::kVerticalLine : Guideline::kHorizontalLine);
}

void DirectSolver::solve() {
  container_.resetFinalResolution();
  for (ConstraintWidget* child : container_.getChildren()) child->resetFinalResolution();
  solveOrientation(kHorizontal);
  solveOrientation(kVertical);
  for (ConstraintWidget* child : container_.getChildren()) {
    if (!child->isMeasureRequested() || !canMeasure(*child)) continue;
    container_.measureChild(*child);
    for (const size_t orientation : {kHorizontal, kVertical}) {
      if (!child->asGuideline() || isGuidelineFor(*child, orientation)) visit(*child, orientation);
    }
  }
}

void DirectSolver::solveOrientation(size_t orientation) {
  if (container_.behaviour[orientation] == Behaviour::Fixed) {
    container_.setFinalFrame(orientation, 0, container_.getSize(orientation));
  } else {
    container_.setFinalStart(orientation, 0);
  }
  for (ConstraintWidget* child : container_.getChildren()) {
    if (isGuidelineFor(*child, orientation)) child->asGuideline()->resolve(container_);
  }
  for (ConstraintWidget* child : container_.getChildren()) {
    if (isGuidelineFor(*child, orientation)) visit(*child, orientation);
  }
  visit(container_, orientation);
  for (ConstraintWidget* child : container_.getChildren()) {
    Barrier* barrier = child->asBarrier();
    if (barrier && barrier->getOrientation() == orientation && barrier->resolve()) {
      visit(*barrier, orientation);
    }
  }
}

void DirectSolver::visit(ConstraintWidget& widget, size_t orientation) {
  if (widget.solvingPassDone[orientation]) return;
  if (!widget.asContainer()) measureIfPossible(widget);
  // Copies, as setFinalFrame() of a widget that is connected in a circle would change these.
  const ConstraintAnchor& from = widget.begin(orientation);
  const ConstraintAnchor& to = widget.end(orientation);
  const Int fromValue = from.getFinalValue();
  const Int toValue = to.getFinalValue();
  if (from.hasFinalValue()) {
    for (ConstraintAnchor* dependent : from.getDependents()) {
      visitDependent(*dependent, orientation, fromValue);
    }
  }
  if (widget.asGuideline()) return;
  if (to.hasFinalValue()) {
    for (ConstraintAnchor* dependent : to.getDependents()) {
      visitDependent(*dependent, orientation, toValue);
    }
  }
  if (orientation == kVertical && widget.baseline.hasFinalValue()) {
    const Int value = widget.baseline.getFinalValue();
    for (ConstraintAnchor* dependent : widget.baseline.getDependents()) {
      visitBaselineDependent(*dependent, value);
    }
  }
  widget.solvingPassDone[orientation] = true;
}

void DirectSolver::visitDependent(ConstraintAnchor& dependent, size_t orientation,
                                  Int targetValue) {
  ConstraintWidget& widget = dependent.owner;
  const bool measurable = measureIfPossible(widget);
  const ConstraintAnchor& from = fromAnchor(widget, orientation);
  const ConstraintAnchor& to = toAnchor(widget, orientation);
  const auto hasFinalTarget = [](const ConstraintAnchor& anchor) {
    return anchor.getTarget() && anchor.getTarget()->hasFinalValue();
  };
  const bool bothFinal =
      (&dependent == &from && hasFinalTarget(to)) || (&dependent == &to && hasFinalTarget(from));

  if (widget.behaviour[orientation] != Behaviour::MatchConstraint || measurable) {
    if (widget.isMeasureRequested()) return;
    if (&dependent == &from && !to.isConnected()) {
      const Int start = targetValue + from.getMargin();
      finish(widget, orientation, start, start + widget.getSize(orientation));
    } else if (&dependent == &to && !from.isConnected()) {
      const Int stop = targetValue - to.getMargin();
      finish(widget, orientation, stop - widget.getSize(orientation), stop);
    } else if (bothFinal && !widget.isInChain(orientation)) {
      center(widget, orientation);
    }
    return;
  }
  const bool spreads =
      widget.visibility == Visibility::Gone ||
      (widget.matchStyle[orientation] == MatchStyle::Spread && widget.dimensionRatio == 0);
  if (bothFinal && spreads && widget.matchMax[orientation] >= 0 &&
      widget.matchMin[orientation] >= 0 && !widget.isInChain(orientation) &&
      !widget.inVirtualLayout) {
    matchConstraint(widget, orientation);
  }
}

void DirectSolver::visitBaselineDependent(ConstraintAnchor& dependent, Int targetValue) {
  ConstraintWidget& widget = dependent.owner;
  const bool measurable = measureIfPossible(widget);
  if (widget.behaviour[kVertical] == Behaviour::MatchConstraint && !measurable) return;
  if (widget.isMeasureRequested() || &dependent != &widget.baseline) return;
  widget.setFinalBaseline(targetValue + dependent.getMargin());
  visit(widget, kVertical);
}

void DirectSolver::center(ConstraintWidget& widget, size_t orientation) {
  const ConstraintAnchor& from = fromAnchor(widget, orientation);
  const ConstraintAnchor& to = toAnchor(widget, orientation);
  float bias = widget.bias[orientation];
  const Int start = from.getTarget()->getFinalValue();
  const Int stop = to.getTarget()->getFinalValue();
  Int space1 = start + from.getMargin();
  Int space2 = stop - to.getMargin();
  if (start == stop) {
    bias = 0.5f;
    space1 = start;
    space2 = stop;
  }
  const bool backwards = space1 > space2;
  const Int size = widget.getSize(orientation);
  const Int distance = (backwards ? space1 - space2 : space2 - space1) - size;
  const Int offset = distance > 0 ? Int::fromFloat(0.5f + bias * toFloat(distance))
                                  : Int::fromFloat(bias * toFloat(distance));
  if (!backwards) {
    finish(widget, orientation, space1 + offset, space1 + offset + size);
    return;
  }
  // Android goes the other way only vertically.
  const Int position = orientation == kHorizontal ? space1 + offset : space1 - offset;
  finish(widget, orientation, position, position - size);
}

void DirectSolver::matchConstraint(ConstraintWidget& widget, size_t orientation) {
  const ConstraintAnchor& from = fromAnchor(widget, orientation);
  const ConstraintAnchor& to = toAnchor(widget, orientation);
  const Int space1 = from.getTarget()->getFinalValue() + from.getMargin();
  const Int space2 = to.getTarget()->getFinalValue() - to.getMargin();
  if (space2 < space1) return;
  Int size = widget.getSize(orientation);
  if (widget.visibility != Visibility::Gone) {
    size = max(widget.matchMin[orientation], space2 - space1);
    if (widget.matchMax[orientation] > 0) size = min(widget.matchMax[orientation], size);
  }
  const Int distance = space2 - space1 - size;
  const Int start = space1 + Int::fromFloat(0.5f + widget.bias[orientation] * toFloat(distance));
  finish(widget, orientation, start, start + size);
}

bool DirectSolver::measureIfPossible(ConstraintWidget& widget) {
  const bool measurable = canMeasure(widget);
  if (measurable && widget.isMeasureRequested()) container_.measureChild(widget);
  return measurable;
}

bool DirectSolver::canMeasure(const ConstraintWidget& widget) {
  const auto isFixed = [&widget](size_t orientation) {
    if (widget.isResolved(orientation)) return true;
    switch (widget.behaviour[orientation]) {
      case Behaviour::Fixed:
      case Behaviour::WrapContent: return true;
      case Behaviour::MatchConstraint:
        if (widget.matchStyle[orientation] == MatchStyle::Spread) {
          return widget.dimensionRatio == 0 && widget.hasDanglingDimension(orientation);
        }
        return widget.matchStyle[orientation] == MatchStyle::Wrap &&
               widget.hasResolvedTargets(orientation, widget.getSize(orientation));
      case Behaviour::MatchParent: break;
    }
    return false;
  };
  const bool horizontal = isFixed(kHorizontal);
  const bool vertical = isFixed(kVertical);
  return widget.dimensionRatio > 0 ? horizontal || vertical : horizontal && vertical;
}

}  // namespace

void solveDirectly(ConstraintWidgetContainer& container) { DirectSolver(container).solve(); }

}  // namespace hydroid::view::constraint
