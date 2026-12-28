// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, WidgetContainer, ConstraintWidgetContainer,
// BasicMeasure and Optimizer of ConstraintLayout 2.2.2.

#include "ConstraintWidgetContainer.h"

#include <algorithm>

#include "Barrier.h"
#include "Chain.h"
#include "Direct.h"
#include "FloatMath.h"
#include "Guideline.h"
#include "VirtualLayout.h"

namespace hydroid::view::constraint {
namespace {

constexpr int kMaxIterations = 8;

bool contains(const std::vector<ConstraintWidget*>& widgets, const ConstraintWidget* widget) {
  return std::find(widgets.begin(), widgets.end(), widget) != widgets.end();
}

// Both sizes come from the connections, so there is nothing to measure before those are solved.
bool isSizedByConstraints(const ConstraintWidget& widget) {
  const auto isSized = [&widget](size_t orientation) {
    return widget.behaviour[orientation] == Behaviour::MatchConstraint &&
           widget.matchStyle[orientation] != MatchStyle::Wrap;
  };
  return isSized(kHorizontal) && isSized(kVertical);
}

void applyMeasured(ConstraintWidget& widget, const Measure& measure) {
  widget.setSize(kHorizontal, measure.measuredSize[kHorizontal]);
  widget.setSize(kVertical, measure.measuredSize[kVertical]);
  widget.setBaselineDistance(measure.measuredBaseline);
}

}  // namespace

ConstraintWidgetContainer::~ConstraintWidgetContainer() { removeAllChildren(); }

void ConstraintWidgetContainer::add(ConstraintWidget& widget) {
  if (widget.parent) widget.parent->forget(widget);
  children_.push_back(&widget);
  widget.parent = this;
}

void ConstraintWidgetContainer::removeAllChildren() {
  for (ConstraintWidget* child : children_) child->parent = nullptr;
  children_.clear();
}

void ConstraintWidgetContainer::forget(ConstraintWidget& widget) {
  children_.erase(std::remove(children_.begin(), children_.end(), &widget), children_.end());
  widget.parent = nullptr;
}

void ConstraintWidgetContainer::addWrapVariables(size_t orientation, ConstraintAnchor& from,
                                                 ConstraintAnchor& to) {
  // The largest one is what Android takes for both.
  const auto keep = [](ConstraintAnchor*& kept, ConstraintAnchor& anchor) {
    if (!kept || anchor.getFinalValue() > kept->getFinalValue()) kept = &anchor;
  };
  keep(wrapFrom_[orientation], from);
  keep(wrapTo_[orientation], to);
}

void ConstraintWidgetContainer::measure(Int paddingX, Int paddingY) {
  paddingLeft = paddingX;
  paddingTop = paddingY;
  if (children_.empty()) return;
  const PerOrientation<Int> startSize{getWidth(), getHeight()};
  measureChildren();
  solve(0, startSize);

  std::vector<ConstraintWidget*> variable;
  bool needsSolverPass = false;
  for (ConstraintWidget* child : children_) {
    if (child->behaviour[kHorizontal] != Behaviour::MatchConstraint &&
        child->behaviour[kVertical] != Behaviour::MatchConstraint) {
      continue;
    }
    if (VirtualLayout* virtualLayout = child->asVirtualLayout()) {
      needsSolverPass |= measureAgain(*child, Measure::Strategy::TryGivenDimensions);
      needsSolverPass |= virtualLayout->needsSolverPass();
    } else if (!child->asBarrier() && !child->asGuideline() &&
               child->visibility != Visibility::Gone) {
      variable.push_back(child);
    }
  }
  for (int i = 0; i < 2; i++) {
    for (ConstraintWidget* child : variable) {
      needsSolverPass |= measureAgain(*child, i == 0 ? Measure::Strategy::TryGivenDimensions
                                                     : Measure::Strategy::UseGivenDimensions);
    }
    if (!needsSolverPass) break;
    solve(1 + i, startSize);
    needsSolverPass = false;
  }
}

void ConstraintWidgetContainer::measureChildren() {
  for (ConstraintWidget* child : children_) {
    if (child->asGuideline() || child->asBarrier() || child->inVirtualLayout ||
        isSizedByConstraints(*child)) {
      continue;
    }
    if (!child->asVirtualLayout()) {
      // The direct pass measures these, once their size is known.
      const auto isSpread = [child](size_t orientation) {
        return child->behaviour[orientation] == Behaviour::MatchConstraint &&
               child->matchStyle[orientation] == MatchStyle::Spread;
      };
      const bool matchesWidth = child->behaviour[kHorizontal] == Behaviour::MatchConstraint;
      const bool matchesHeight = child->behaviour[kVertical] == Behaviour::MatchConstraint;
      // Android looks at the horizontal chain for both.
      const bool inChain = child->isInChain(kHorizontal);
      if (isSpread(kHorizontal) && !matchesHeight && !inChain) continue;
      if (isSpread(kVertical) && !matchesWidth && !inChain) continue;
      if ((matchesWidth || matchesHeight) && child->dimensionRatio > 0) continue;
    }
    measureAgain(*child, Measure::Strategy::SelfDimensions);
  }
  measurer.didMeasures();
}

// Whether the size of the child is another one than before, or it asks for a pass itself.
bool ConstraintWidgetContainer::measureAgain(ConstraintWidget& widget, Measure::Strategy strategy) {
  const Int oldWidth = widget.getWidth();
  const Int oldHeight = widget.getHeight();
  const Int oldBaseline = widget.baselineDistance;
  Measure measure;
  measure.behaviour = widget.behaviour;
  measure.size = {oldWidth, oldHeight};
  measure.strategy = strategy;
  if (widget.dimensionRatio > 0) {
    for (const size_t orientation : {kHorizontal, kVertical}) {
      if (widget.behaviour[orientation] == Behaviour::MatchConstraint &&
          widget.resolvedMatchStyle[orientation] == MatchStyle::RatioResolved) {
        measure.behaviour[orientation] = Behaviour::Fixed;
      }
    }
  }
  measurer.measure(widget, measure);
  applyMeasured(widget, measure);
  return measure.measuredNeedsSolverPass || widget.getWidth() != oldWidth ||
         widget.getHeight() != oldHeight ||
         (widget.hasBaseline && widget.baselineDistance != oldBaseline);
}

void ConstraintWidgetContainer::measureChild(ConstraintWidget& widget) {
  if (widget.visibility == Visibility::Gone || widget.asGuideline() || widget.asBarrier()) return;
  Measure measure;
  measure.behaviour = widget.behaviour;
  measure.size = {widget.getWidth(), widget.getHeight()};
  PerOrientation<bool> matches{};
  PerOrientation<bool> useRatio{};
  for (const size_t orientation : {kHorizontal, kVertical}) {
    matches[orientation] = widget.behaviour[orientation] == Behaviour::MatchConstraint;
    useRatio[orientation] = matches[orientation] && widget.dimensionRatio > 0;
  }
  for (const size_t orientation : {kHorizontal, kVertical}) {
    const size_t opposite = 1 - orientation;
    if (matches[orientation] && widget.hasDanglingDimension(orientation) &&
        widget.matchStyle[orientation] == MatchStyle::Spread && !useRatio[orientation]) {
      matches[orientation] = false;
      measure.behaviour[orientation] =
          matches[opposite] && widget.matchStyle[opposite] == MatchStyle::Spread
              ? Behaviour::Fixed
              : Behaviour::WrapContent;
    }
  }
  for (const size_t orientation : {kHorizontal, kVertical}) {
    if (!widget.isResolved(orientation)) continue;
    matches[orientation] = false;
    measure.behaviour[orientation] = Behaviour::Fixed;
  }
  for (const size_t orientation : {kHorizontal, kVertical}) {
    const size_t opposite = 1 - orientation;
    if (!useRatio[orientation]) continue;
    if (widget.resolvedMatchStyle[orientation] == MatchStyle::RatioResolved) {
      measure.behaviour[orientation] = Behaviour::Fixed;
    } else if (!matches[opposite]) {
      Int length = measure.size[opposite];
      if (measure.behaviour[opposite] != Behaviour::Fixed) {
        measure.behaviour[orientation] = Behaviour::WrapContent;
        measurer.measure(widget, measure);
        length = measure.measuredSize[opposite];
      }
      measure.behaviour[orientation] = Behaviour::Fixed;
      const bool divide = orientation == kVertical && widget.ratioSide == RatioSide::Any;
      measure.size[orientation] = Int::fromFloat(divide ? toFloat(length) / widget.dimensionRatio
                                                        : widget.dimensionRatio * toFloat(length));
    }
  }
  measurer.measure(widget, measure);
  applyMeasured(widget, measure);
}

void ConstraintWidgetContainer::solve(int pass, const PerOrientation<Int>& startSize) {
  size = startSize;
  layout(pass);
}

void ConstraintWidgetContainer::layout(int pass) {
  // The system has pointers to the anchors, which must not stay there.
  struct SystemReset {
    LinearSystem& system;
    ~SystemReset() { system.reset(); }
  } const systemReset{system_};

  position = {};
  tooSmall_ = {};
  const PerOrientation<Int> startSize{max(0, getWidth()), max(0, getHeight())};
  const PerOrientation<Behaviour> startBehaviour = behaviour;

  if (pass == 0) {
    solveDirectly(*this);
    for (ConstraintWidget* child : children_) {
      if (child->isMeasureRequested() && !child->asGuideline() && !child->asBarrier() &&
          !child->asVirtualLayout() && !child->inVirtualLayout && !isSizedByConstraints(*child)) {
        measureChild(*child);
      }
    }
  }

  bool overridden = false;
  bool needsSolving = true;
  for (int count = 1; needsSolving; count++) {
    try {
      solveOnce();
    } catch (const LinearSystem::Error&) {
      // Android goes on with what values there are too.
    }
    updateFromSolver(system_);
    needsSolving = false;
    for (ConstraintWidget* child : children_) {
      child->updateFromSolver(system_);
      needsSolving |= child->hasDimensionOverride();
    }

    const auto fix = [&](size_t orientation, Int length) {
      setSize(orientation, length);
      behaviour[orientation] = Behaviour::Fixed;
      overridden = true;
      needsSolving = true;
    };
    for (const size_t orientation : {kHorizontal, kVertical}) {
      if (minSize[orientation] > getSize(orientation)) fix(orientation, minSize[orientation]);
    }
    if (!overridden) {
      for (const size_t orientation : {kHorizontal, kVertical}) {
        if (behaviour[orientation] == Behaviour::WrapContent && startSize[orientation] > 0 &&
            getSize(orientation) > startSize[orientation]) {
          tooSmall_[orientation] = true;
          fix(orientation, startSize[orientation]);
        }
      }
    }
    if (count > kMaxIterations) needsSolving = false;
  }
  behaviour = startBehaviour;
}

void ConstraintWidgetContainer::solveOnce() {
  system_.reset();
  chains_ = {};
  wrapFrom_ = {};
  wrapTo_ = {};
  createObjectVariables(system_);
  for (ConstraintWidget* child : children_) child->createObjectVariables(system_);
  addChildrenToSolver();
  for (const size_t orientation : {kVertical, kHorizontal}) {
    if (wrapFrom_[orientation]) {
      system_.addGreaterThan(system_.createObjectVariable(wrapFrom_[orientation]),
                             &begin(orientation).solverVariable, 0, Strength::kEquality);
    }
    if (wrapTo_[orientation]) {
      system_.addGreaterThan(&end(orientation).solverVariable,
                             system_.createObjectVariable(wrapTo_[orientation]), 0,
                             Strength::kEquality);
    }
  }
  system_.minimize();
}

void ConstraintWidgetContainer::addChildrenToSolver() {
  addToSolver(system_);
  for (ConstraintWidget* child : children_) child->inBarrier = {};
  for (ConstraintWidget* child : children_) {
    if (Barrier* barrier = child->asBarrier()) barrier->markWidgets();
  }

  std::vector<ConstraintWidget*> layouts;
  for (ConstraintWidget* child : children_) {
    if (child->asVirtualLayout()) {
      layouts.push_back(child);
    } else if (child->asGuideline()) {
      child->addToSolver(system_);
    }
  }
  // Those with others of them inside come first.
  while (!layouts.empty()) {
    const auto outer = std::find_if(layouts.begin(), layouts.end(), [&](ConstraintWidget* layout) {
      const std::vector<ConstraintWidget*>& widgets = layout->asVirtualLayout()->widgets;
      return std::any_of(widgets.begin(), widgets.end(),
                         [&](const ConstraintWidget* widget) { return contains(layouts, widget); });
    });
    if (outer == layouts.end()) break;
    (*outer)->addToSolver(system_);
    layouts.erase(outer);
  }
  for (ConstraintWidget* layout : layouts) layout->addToSolver(system_);

  for (ConstraintWidget* child : children_) {
    checkMatchParent(*child);
    if (!child->asVirtualLayout() && !child->asGuideline()) child->addToSolver(system_);
  }
  for (const size_t orientation : {kHorizontal, kVertical}) {
    for (ConstraintWidget* first : chains_[orientation]) {
      applyChainConstraints(*this, system_, *first, orientation);
    }
  }
}

// A child as large as the parent has its position from that alone, and none from connections.
void ConstraintWidgetContainer::checkMatchParent(ConstraintWidget& widget) {
  widget.solvedByParent = {};
  for (const size_t orientation : {kHorizontal, kVertical}) {
    if (behaviour[orientation] == Behaviour::WrapContent ||
        widget.behaviour[orientation] != Behaviour::MatchParent) {
      continue;
    }
    // Those of the widget itself, which a guideline has too.
    ConstraintAnchor& from = orientation == kHorizontal ? widget.left : widget.top;
    ConstraintAnchor& to = orientation == kHorizontal ? widget.right : widget.bottom;
    const Int start = from.margin;
    const Int stop = getSize(orientation) - to.margin;
    system_.addEquality(system_.createObjectVariable(&from), start);
    system_.addEquality(system_.createObjectVariable(&to), stop);
    if (orientation == kVertical &&
        (widget.baselineDistance > 0 || widget.visibility == Visibility::Gone)) {
      system_.addEquality(system_.createObjectVariable(&widget.baseline),
                          start + widget.baselineDistance);
    }
    widget.solvedByParent[orientation] = true;
    widget.setDimension(orientation, start, stop);
  }
}

}  // namespace hydroid::view::constraint
