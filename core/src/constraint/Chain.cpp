// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Chain and ChainHead of ConstraintLayout 2.2.2.

#include "Chain.h"

#include <vector>

#include "FloatMath.h"

namespace hydroid::view::constraint {
namespace {

struct ChainHead {
  ChainHead(ConstraintWidget& firstWidget, size_t chainOrientation, bool isRtl);

  // The one after `widget` that is not gone, or null.
  ConstraintWidget* nextVisible(const ConstraintWidget& widget) const;

  size_t orientation;
  ConstraintWidget* first;
  ConstraintWidget* last = nullptr;
  ConstraintWidget* firstVisible = nullptr;
  ConstraintWidget* lastVisible = nullptr;
  // Has the style and the bias of the chain.
  ConstraintWidget* head = nullptr;
  int32_t count = 0;
  int32_t matchCount = 0;
  float totalWeight = 0;
  bool hasUndefinedWeights = false;
  // Some have a weight and some do not.
  bool hasComplexWeights = false;
  std::vector<ConstraintWidget*> weighted;
};

ChainHead::ChainHead(ConstraintWidget& firstWidget, size_t chainOrientation, bool isRtl)
    : orientation(chainOrientation), first(&firstWidget) {
  bool hasDefinedWeights = false;
  for (ConstraintWidget* widget = first; widget;) {
    count++;
    widget->nextInChain[orientation] = nullptr;
    if (last) last->nextInChain[orientation] = widget;
    last = widget;
    if (widget->visibility != Visibility::Gone) {
      if (!firstVisible) firstVisible = widget;
      lastVisible = widget;
      const MatchStyle style = widget->resolvedMatchStyle[orientation];
      if (widget->behaviour[orientation] == Behaviour::MatchConstraint &&
          (style == MatchStyle::Spread || style == MatchStyle::Ratio ||
           style == MatchStyle::Percent)) {
        matchCount++;
        const float weight = widget->weight[orientation];
        if (weight > 0) totalWeight += weight;
        if (style != MatchStyle::Percent) {
          (weight < 0 ? hasUndefinedWeights : hasDefinedWeights) = true;
          weighted.push_back(widget);
        }
      }
    }
    const ConstraintAnchor* target = widget->end(orientation).getTarget();
    ConstraintWidget* next = target ? &target->owner : nullptr;
    // Android does not come to an end for a chain whose last one is connected to the first.
    if (next && (next == first || !next->begin(orientation).getTarget() ||
                 &next->begin(orientation).getTarget()->owner != widget)) {
      next = nullptr;
    }
    widget = next;
  }
  head = orientation == kHorizontal && isRtl ? last : first;
  hasComplexWeights = hasDefinedWeights && hasUndefinedWeights;
}

ConstraintWidget* ChainHead::nextVisible(const ConstraintWidget& widget) const {
  ConstraintWidget* next = widget.nextInChain[orientation];
  while (next && next->visibility == Visibility::Gone) next = next->nextInChain[orientation];
  return next;
}

SolverVariable* targetVariable(const ConstraintAnchor& anchor) {
  return anchor.getTarget() ? &anchor.getTarget()->solverVariable : nullptr;
}

bool isSpreadOnly(const ConstraintWidget& widget, size_t orientation) {
  return widget.behaviour[orientation] == Behaviour::MatchConstraint &&
         widget.resolvedMatchStyle[orientation] == MatchStyle::Spread;
}

// Each one after the one before.
void addOrder(ConstraintWidgetContainer& container, LinearSystem& system, const ChainHead& chain) {
  const size_t orientation = chain.orientation;
  const bool packed = chain.head->chainStyle[orientation] == ChainStyle::Packed;
  const bool wraps = container.behaviour[orientation] == Behaviour::WrapContent;
  for (ConstraintWidget* widget = chain.first; widget; widget = widget->nextInChain[orientation]) {
    ConstraintAnchor& from = widget->begin(orientation);
    int32_t strength = packed ? Strength::kLow : Strength::kHighest;
    if (packed && widget != chain.first && widget != chain.firstVisible) {
      strength = Strength::kFixed;
    }
    if (ConstraintAnchor* target = from.getTarget()) {
      Int margin = from.getMargin();
      if (widget != chain.first) margin += target->getMargin();
      system.addGreaterThan(&from.solverVariable, &target->solverVariable, margin,
                            widget == chain.firstVisible ? Strength::kBarrier : Strength::kFixed);
      if ((isSpreadOnly(*widget, orientation) && !packed) ||
          (widget == chain.firstVisible && packed && widget->inBarrier[orientation])) {
        strength = Strength::kEquality;
      }
      system.addEquality(&from.solverVariable, &target->solverVariable, margin, strength);
    }
    if (wraps) {
      if (widget->visibility != Visibility::Gone &&
          widget->behaviour[orientation] == Behaviour::MatchConstraint) {
        system.addGreaterThan(&widget->end(orientation).solverVariable, &from.solverVariable, 0,
                              Strength::kEquality);
      }
      system.addGreaterThan(&from.solverVariable, &container.begin(orientation).solverVariable, 0,
                            Strength::kFixed);
    }
  }

  ConstraintAnchor& chainEnd = chain.last->end(orientation);
  if (chain.lastVisible && chainEnd.isConnected()) {
    ConstraintAnchor& to = chain.lastVisible->end(orientation);
    if (to.getTarget() && &to.getTarget()->owner == &container) {
      if (packed) {
        system.addEquality(&to.solverVariable, targetVariable(to), -to.getMargin(),
                           Strength::kHighest);
      } else if (isSpreadOnly(*chain.lastVisible, orientation)) {
        system.addEquality(&to.solverVariable, targetVariable(to), -to.getMargin(),
                           Strength::kEquality);
      }
    }
    system.addLowerThan(&to.solverVariable, targetVariable(chainEnd), -to.getMargin(),
                        Strength::kBarrier);
  }
  if (wraps) {
    system.addGreaterThan(&container.end(orientation).solverVariable, &chainEnd.solverVariable,
                          chainEnd.getMargin(), Strength::kFixed);
  }
}

void addWeights(LinearSystem& system, const ChainHead& chain) {
  if (chain.weighted.size() < 2) return;
  const size_t orientation = chain.orientation;
  const float totalWeight = chain.hasUndefinedWeights && !chain.hasComplexWeights
                                ? toFloat(chain.matchCount)
                                : chain.totalWeight;
  ConstraintWidget* previous = nullptr;
  float previousWeight = 0;
  for (ConstraintWidget* widget : chain.weighted) {
    SolverVariable* const from = &widget->begin(orientation).solverVariable;
    SolverVariable* const to = &widget->end(orientation).solverVariable;
    float weight = widget->weight[orientation];
    if (weight < 0) {
      if (chain.hasComplexWeights) {
        system.addEquality(to, from, 0, Strength::kHighest);
        continue;
      }
      weight = 1;
    }
    if (weight == 0) {
      system.addEquality(to, from, 0, Strength::kFixed);
      continue;
    }
    if (previous) {
      system.addEqualMatchDimensions(previousWeight, totalWeight, weight,
                                     &previous->begin(orientation).solverVariable,
                                     &previous->end(orientation).solverVariable, from, to);
    }
    previous = widget;
    previousWeight = weight;
  }
}

// All of them as one, by the bias.
void addPacked(LinearSystem& system, const ChainHead& chain) {
  const size_t orientation = chain.orientation;
  SolverVariable* const fromTarget = targetVariable(chain.first->begin(orientation));
  SolverVariable* const toTarget = targetVariable(chain.last->end(orientation));
  if (!fromTarget || !toTarget) return;
  ConstraintAnchor& from = chain.firstVisible->begin(orientation);
  ConstraintAnchor& to = chain.lastVisible->end(orientation);
  system.addCentering(&from.solverVariable, fromTarget, from.getMargin(),
                      chain.head->bias[orientation], toTarget, &to.solverVariable, to.getMargin(),
                      Strength::kCentering);
}

// The same space on both sides of each.
void addSpread(LinearSystem& system, const ChainHead& chain) {
  const size_t orientation = chain.orientation;
  const int32_t strength = chain.matchCount > 0 && chain.count == chain.matchCount
                               ? Strength::kFixed
                               : Strength::kEquality;
  ConstraintWidget* previous = chain.firstVisible;
  for (ConstraintWidget* widget = chain.firstVisible; widget;) {
    ConstraintWidget* const next = chain.nextVisible(*widget);
    if (next || widget == chain.lastVisible) {
      ConstraintAnchor& from = widget->begin(orientation);
      ConstraintAnchor& to = widget->end(orientation);
      SolverVariable* const fromTarget = widget == previous
                                             ? targetVariable(chain.first->begin(orientation))
                                             : &previous->end(orientation).solverVariable;
      ConstraintAnchor* const after =
          next ? &next->begin(orientation) : chain.last->end(orientation).getTarget();
      if (fromTarget && after) {
        Int fromMargin = from.getMargin();
        if (widget != chain.firstVisible) fromMargin += previous->end(orientation).getMargin();
        Int toMargin = to.getMargin();
        if (widget != chain.lastVisible) toMargin += after->getMargin();
        system.addCentering(&from.solverVariable, fromTarget, fromMargin, 0.5f,
                            &after->solverVariable, &to.solverVariable, toMargin, strength);
      }
    }
    previous = widget;
    widget = next;
  }
}

// The same space between them, and none before the first and after the last.
void addSpreadInside(LinearSystem& system, const ChainHead& chain) {
  const size_t orientation = chain.orientation;
  const int32_t strength = chain.matchCount > 0 && chain.count == chain.matchCount
                               ? Strength::kFixed
                               : Strength::kHighest;
  ConstraintWidget* previous = chain.firstVisible;
  for (ConstraintWidget* widget = chain.firstVisible; widget;) {
    ConstraintWidget* next = chain.nextVisible(*widget);
    if (widget != chain.firstVisible && widget != chain.lastVisible && next) {
      // Android goes no further than the one before the last.
      if (next == chain.lastVisible) next = nullptr;
      ConstraintAnchor& from = widget->begin(orientation);
      ConstraintAnchor& to = widget->end(orientation);
      ConstraintAnchor& after = (next ? next : chain.lastVisible)->begin(orientation);
      SolverVariable* const afterTarget = next ? targetVariable(after) : &to.solverVariable;
      if (afterTarget) {
        system.addCentering(&from.solverVariable, &previous->end(orientation).solverVariable,
                            from.getMargin() + previous->end(orientation).getMargin(), 0.5f,
                            &after.solverVariable, afterTarget, to.getMargin() + after.getMargin(),
                            strength);
      }
    }
    previous = widget;
    widget = next;
  }
  ConstraintAnchor& from = chain.firstVisible->begin(orientation);
  ConstraintAnchor& to = chain.lastVisible->end(orientation);
  if (SolverVariable* fromTarget = targetVariable(chain.first->begin(orientation))) {
    system.addEquality(&from.solverVariable, fromTarget, from.getMargin(), Strength::kEquality);
  }
  if (SolverVariable* toTarget = targetVariable(chain.last->end(orientation))) {
    system.addEquality(&to.solverVariable, toTarget, -to.getMargin(), Strength::kEquality);
  }
}

}  // namespace

void applyChainConstraints(ConstraintWidgetContainer& container, LinearSystem& system,
                           ConstraintWidget& first, size_t orientation) {
  const ChainHead chain(first, orientation, container.isRtl);
  addOrder(container, system, chain);
  addWeights(system, chain);
  if (!chain.firstVisible) return;

  const ChainStyle style = chain.head->chainStyle[orientation];
  if (chain.firstVisible == chain.lastVisible || style == ChainStyle::Packed) {
    addPacked(system, chain);
  } else if (style == ChainStyle::Spread) {
    addSpread(system, chain);
  } else {
    addSpreadInside(system, chain);
  }
  if (style == ChainStyle::Packed || chain.firstVisible == chain.lastVisible) return;

  // And the whole of it in the middle.
  ConstraintAnchor& from = chain.firstVisible->begin(orientation);
  ConstraintAnchor& to = chain.lastVisible->end(orientation);
  SolverVariable* const fromTarget = targetVariable(from);
  SolverVariable* const toTarget = targetVariable(chain.last->end(orientation));
  if (fromTarget && toTarget) {
    system.addCentering(&from.solverVariable, fromTarget, from.getMargin(), 0.5f, toTarget,
                        &to.solverVariable, to.getMargin(), Strength::kEquality);
  }
}

}  // namespace hydroid::view::constraint
