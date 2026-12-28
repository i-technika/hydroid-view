// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintWidget of ConstraintLayout 2.2.2.

#include "ConstraintWidget.h"

#include <algorithm>
#include <cmath>
#include <locale>
#include <optional>
#include <sstream>

#include "Barrier.h"
#include "ConstraintWidgetContainer.h"
#include "FloatMath.h"
#include "Guideline.h"

namespace hydroid::view::constraint {
namespace {

// As Float.parseFloat for decimal numbers. The rest it takes is of no use for a ratio.
std::optional<float> parseFloat(const std::string& text) {
  const char* const spaces = " \t\r\n";
  const size_t first = text.find_first_not_of(spaces);
  if (first == std::string::npos) return std::nullopt;
  std::string number = text.substr(first, text.find_last_not_of(spaces) - first + 1);
  if (number.find_first_of("fFdD") == number.size() - 1) number.pop_back();
  if (number.empty() || number.find_first_not_of("+-.0123456789eE") != std::string::npos) {
    return std::nullopt;
  }
  std::istringstream stream(number);
  stream.imbue(std::locale::classic());
  float value = 0;
  if (!(stream >> value) || stream.peek() != std::istringstream::traits_type::eof()) {
    return std::nullopt;
  }
  return value;
}

bool isLetter(const std::string& text, char lower) {
  return text.size() == 1 && (text[0] == lower || text[0] == lower - 'a' + 'A');
}

bool isLimit(Int value) {
  return value == std::numeric_limits<int32_t>::min() ||
         value == std::numeric_limits<int32_t>::max();
}

}  // namespace

ConstraintWidget::~ConstraintWidget() {
  if (parent) parent->forget(*this);
}

void ConstraintWidget::reset() {
  if (parent) parent->forget(*this);
  resetAnchors();
  visibility = Visibility::Visible;
  behaviour = {};
  position = {};
  size = {};
  minSize = {};
  maxSize = {kNoMax, kNoMax};
  bias = {0.5f, 0.5f};
  weight = {-1, -1};
  chainStyle = {};
  circleAngle = std::numeric_limits<float>::quiet_NaN();
  dimensionRatio = 0;
  ratioSide = RatioSide::Any;
  baselineDistance = 0;
  matchStyle = {};
  matchMin = {};
  // Not 0, which is what no maximum is for a new widget.
  matchMax = {kNoMax, kNoMax};
  matchPercent = {1, 1};
  resolvedMatchStyle = {};
  inBarrier = {};
  inVirtualLayout = false;
  solvedByParent = {};
  measureRequested = true;
  override_ = {-1, -1};
  resolvedRatioSide_ = RatioSide::Any;
  resolvedRatio_ = 1;
}

ConstraintAnchor* ConstraintWidget::getAnchor(ConstraintAnchor::Type type) {
  switch (type) {
    case ConstraintAnchor::Type::Left: return &left;
    case ConstraintAnchor::Type::Top: return &top;
    case ConstraintAnchor::Type::Right: return &right;
    case ConstraintAnchor::Type::Bottom: return &bottom;
    case ConstraintAnchor::Type::Baseline: return &baseline;
    case ConstraintAnchor::Type::Center: return &center;
  }
  return nullptr;
}

void ConstraintWidget::immediateConnect(ConstraintAnchor::Type from, ConstraintWidget& target,
                                        ConstraintAnchor::Type to, int32_t margin,
                                        int32_t goneMargin) {
  if (ConstraintAnchor* anchor = getAnchor(from)) {
    anchor->connect(target.getAnchor(to), margin, goneMargin);
  }
}

void ConstraintWidget::connect(ConstraintAnchor& from, ConstraintAnchor& to, Int margin) {
  ConstraintAnchor* const anchor = getAnchor(from.type);
  ConstraintAnchor* const target = to.owner.getAnchor(to.type);
  if (!anchor || !target || !anchor->isValidConnection(*target)) return;
  if (from.type == ConstraintAnchor::Type::Baseline) {
    top.reset();
    bottom.reset();
  } else {
    if (from.type == ConstraintAnchor::Type::Top || from.type == ConstraintAnchor::Type::Bottom) {
      baseline.reset();
    }
    if (center.getTarget() != target) center.reset();
  }
  anchor->connect(target, margin);
}

void ConstraintWidget::resetAnchors() {
  for (ConstraintAnchor* anchor : {&left, &top, &right, &bottom, &baseline, &center}) {
    anchor->reset();
  }
}

void ConstraintWidget::connectCircle(ConstraintWidget& target, float angle, int32_t radius) {
  immediateConnect(ConstraintAnchor::Type::Center, target, ConstraintAnchor::Type::Center, radius,
                   0);
  circleAngle = angle;
}

Int ConstraintWidget::getX() const {
  return parent ? parent->paddingLeft + position[kHorizontal] : position[kHorizontal];
}

Int ConstraintWidget::getY() const {
  return parent ? parent->paddingTop + position[kVertical] : position[kVertical];
}

void ConstraintWidget::setDimension(size_t orientation, Int from, Int to) {
  position[orientation] = from;
  setSize(orientation, to - from);
}

void ConstraintWidget::setMatchStyle(size_t orientation, MatchStyle style, int32_t min, int32_t max,
                                     float percent) {
  if (percent > 0 && percent < 1 && style == MatchStyle::Spread) style = MatchStyle::Percent;
  matchStyle[orientation] = style;
  matchMin[orientation] = min;
  matchMax[orientation] = max == kNoMax ? 0 : max;
  matchPercent[orientation] = percent;
}

void ConstraintWidget::setDimensionRatio(const std::string& ratio) {
  if (ratio.empty()) {
    dimensionRatio = 0;
    return;
  }
  RatioSide side = RatioSide::Any;
  size_t start = ratio.find(',');
  if (start != std::string::npos && start > 0 && start < ratio.size() - 1) {
    const std::string dimension = ratio.substr(0, start);
    if (isLetter(dimension, 'w')) side = RatioSide::Horizontal;
    if (isLetter(dimension, 'h')) side = RatioSide::Vertical;
    start++;
  } else {
    start = 0;
  }
  float value = 0;
  const size_t colon = ratio.find(':');
  if (colon != std::string::npos && colon < ratio.size() - 1) {
    // Android has an exception for a colon before the comma.
    if (colon < start) return;
    const std::optional<float> width = parseFloat(ratio.substr(start, colon - start));
    const std::optional<float> height = parseFloat(ratio.substr(colon + 1));
    if (width && height && *width > 0 && *height > 0) {
      value = side == RatioSide::Vertical ? *height / *width : *width / *height;
    }
  } else {
    value = parseFloat(ratio.substr(start)).value_or(0.0f);
  }
  if (value > 0) {
    dimensionRatio = value;
    ratioSide = side;
  }
}

void ConstraintWidget::setBaselineDistance(Int distance) {
  baselineDistance = distance;
  hasBaseline = distance > 0;
}

bool ConstraintWidget::isInChain(size_t orientation) const {
  const auto isMutual = [](const ConstraintAnchor& anchor) {
    return anchor.getTarget() && anchor.getTarget()->getTarget() == &anchor;
  };
  return isMutual(*sides[orientation * 2]) || isMutual(*sides[orientation * 2 + 1]);
}

bool ConstraintWidget::isChainHead(size_t orientation) {
  const ConstraintAnchor& from = begin(orientation);
  const ConstraintAnchor& to = end(orientation);
  return from.getTarget() && from.getTarget()->getTarget() != &from && to.getTarget() &&
         to.getTarget()->getTarget() == &to;
}

bool ConstraintWidget::hasDependencies() const {
  return left.hasDependents() || top.hasDependents() || right.hasDependents() ||
         bottom.hasDependents() || baseline.hasDependents() || center.hasDependents();
}

bool ConstraintWidget::hasDanglingDimension(size_t orientation) const {
  if (orientation == kHorizontal) return !left.isConnected() || !right.isConnected();
  const int targets = (top.isConnected() ? 1 : 0) + (bottom.isConnected() ? 1 : 0) +
                      (baseline.isConnected() ? 1 : 0);
  return targets < 2;
}

bool ConstraintWidget::hasResolvedTargets(size_t orientation, Int length) const {
  const ConstraintAnchor& from = *sides[orientation * 2];
  const ConstraintAnchor& to = *sides[orientation * 2 + 1];
  return from.getTarget() && from.getTarget()->hasFinalValue() && to.getTarget() &&
         to.getTarget()->hasFinalValue() &&
         (to.getTarget()->getFinalValue() - to.getMargin()) -
                 (from.getTarget()->getFinalValue() + from.getMargin()) >=
             length;
}

void ConstraintWidget::setFinalFrame(size_t orientation, Int from, Int to) {
  if (resolved_[orientation]) return;
  begin(orientation).setFinalValue(from);
  end(orientation).setFinalValue(to);
  position[orientation] = from;
  size[orientation] = to - from;
  if (orientation == kVertical && hasBaseline) baseline.setFinalValue(from + baselineDistance);
  resolved_[orientation] = true;
}

void ConstraintWidget::setFinalStart(size_t orientation, Int from) {
  begin(orientation).setFinalValue(from);
  position[orientation] = from;
}

void ConstraintWidget::setFinalBaseline(Int value) {
  if (!hasBaseline) return;
  const Int from = value - baselineDistance;
  position[kVertical] = from;
  top.setFinalValue(from);
  bottom.setFinalValue(from + size[kVertical]);
  baseline.setFinalValue(value);
  resolved_[kVertical] = true;
}

bool ConstraintWidget::isResolved(size_t orientation) const {
  return resolved_[orientation] ||
         (sides[orientation * 2]->hasFinalValue() && sides[orientation * 2 + 1]->hasFinalValue());
}

void ConstraintWidget::resetFinalResolution() {
  resolved_ = {};
  solvingPassDone = {};
  for (ConstraintAnchor* anchor : {&left, &top, &right, &bottom, &baseline, &center}) {
    anchor->resetFinalResolution();
  }
}

void ConstraintWidget::setLastMeasureSpec(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  lastWidthSpec = widthSpec;
  lastHeightSpec = heightSpec;
  measureRequested = false;
}

void ConstraintWidget::createObjectVariables(LinearSystem& system) {
  system.createObjectVariable(&left);
  system.createObjectVariable(&top);
  system.createObjectVariable(&right);
  system.createObjectVariable(&bottom);
  if (baselineDistance > 0) system.createObjectVariable(&baseline);
}

void ConstraintWidget::addToSolver(LinearSystem& system) {
  // The system goes by the order of its variables, so all are made in the order of Android.
  SolverVariable* const leftVariable = system.createObjectVariable(&left);
  SolverVariable* const rightVariable = system.createObjectVariable(&right);
  SolverVariable* const topVariable = system.createObjectVariable(&top);
  SolverVariable* const bottomVariable = system.createObjectVariable(&bottom);
  SolverVariable* const baselineVariable = system.createObjectVariable(&baseline);

  PerOrientation<bool> parentWraps{};
  if (parent) {
    parentWraps[kHorizontal] = parent->behaviour[kHorizontal] == Behaviour::WrapContent &&
                               (wrapBehaviour == WrapBehaviour::Included ||
                                wrapBehaviour == WrapBehaviour::HorizontalOnly);
    parentWraps[kVertical] =
        parent->behaviour[kVertical] == Behaviour::WrapContent &&
        (wrapBehaviour == WrapBehaviour::Included || wrapBehaviour == WrapBehaviour::VerticalOnly);
  }

  const bool gone = visibility == Visibility::Gone;
  if (gone && !hasDependencies() && !inBarrier[kHorizontal] && !inBarrier[kVertical]) return;
  if (addResolved(system, parentWraps)) return;

  PerOrientation<bool> inChain{};
  if (parent) {
    for (const size_t orientation : {kHorizontal, kVertical}) {
      if (isChainHead(orientation)) {
        parent->addChain(*this, orientation);
        inChain[orientation] = true;
      } else {
        inChain[orientation] = isInChain(orientation);
      }
    }
    if (!inChain[kHorizontal] && parentWraps[kHorizontal] && !gone && !left.isConnected() &&
        !right.isConnected()) {
      system.addGreaterThan(system.createObjectVariable(&parent->right), rightVariable, 0,
                            Strength::kLow);
    }
  }

  PerOrientation<Int> lengths{max(size[kHorizontal], minSize[kHorizontal]),
                              max(size[kVertical], minSize[kVertical])};
  bool useRatio = false;
  resolvedRatioSide_ = ratioSide;
  resolvedRatio_ = dimensionRatio;
  resolvedMatchStyle = matchStyle;
  if (dimensionRatio > 0 && !gone) {
    useRatio = true;
    PerOrientation<bool> byRatio{};
    for (const size_t orientation : {kHorizontal, kVertical}) {
      if (behaviour[orientation] != Behaviour::MatchConstraint) continue;
      MatchStyle& style = resolvedMatchStyle[orientation];
      if (style == MatchStyle::Spread) style = MatchStyle::Ratio;
      byRatio[orientation] = style == MatchStyle::Ratio;
    }
    if (byRatio[kHorizontal] && byRatio[kVertical]) {
      setupDimensionRatio();
    } else if (byRatio[kHorizontal]) {
      resolvedRatioSide_ = RatioSide::Horizontal;
      lengths[kHorizontal] = Int::fromFloat(resolvedRatio_ * toFloat(size[kVertical]));
      if (behaviour[kVertical] != Behaviour::MatchConstraint) {
        resolvedMatchStyle[kHorizontal] = MatchStyle::RatioResolved;
        useRatio = false;
      }
    } else if (byRatio[kVertical]) {
      resolvedRatioSide_ = RatioSide::Vertical;
      if (ratioSide == RatioSide::Any) resolvedRatio_ = 1 / resolvedRatio_;
      lengths[kVertical] = Int::fromFloat(resolvedRatio_ * toFloat(size[kHorizontal]));
      if (behaviour[kHorizontal] != Behaviour::MatchConstraint) {
        resolvedMatchStyle[kVertical] = MatchStyle::RatioResolved;
        useRatio = false;
      }
    }
  }

  bool applyPosition = !center.isConnected();
  const auto apply = [&](size_t orientation) {
    const size_t opposite = 1 - orientation;
    Sizing sizing;
    sizing.orientation = orientation;
    sizing.parentWraps = parentWraps[orientation];
    sizing.oppositeParentWraps = parentWraps[opposite];
    sizing.wrapsContent = behaviour[orientation] == Behaviour::WrapContent && asContainer();
    sizing.length = sizing.wrapsContent ? Int(0) : lengths[orientation];
    sizing.useRatio =
        useRatio && (resolvedRatioSide_ == RatioSide::Any ||
                     resolvedRatioSide_ == (orientation == kHorizontal ? RatioSide::Horizontal
                                                                       : RatioSide::Vertical));
    sizing.inChain = inChain[orientation];
    sizing.oppositeInChain = inChain[opposite];
    sizing.match = resolvedMatchStyle[orientation];
    sizing.oppositeMatch = resolvedMatchStyle[opposite];
    sizing.applyPosition = applyPosition;
    if (parent) {
      sizing.parentTo = system.createObjectVariable(&parent->end(orientation));
      sizing.parentFrom = system.createObjectVariable(&parent->begin(orientation));
    }
    applyConstraints(system, sizing);
  };

  if (!solvedByParent[kHorizontal] && !resolved_[kHorizontal]) apply(kHorizontal);
  if (!solvedByParent[kVertical] && !resolved_[kVertical]) {
    if (baselineDistance > 0 || gone) {
      if (baseline.isConnected()) {
        system.addEquality(baselineVariable, topVariable, baselineDistance, Strength::kFixed);
        system.addEquality(baselineVariable, system.createObjectVariable(baseline.getTarget()),
                           baseline.getMargin(), Strength::kFixed);
        applyPosition = false;
        if (parentWraps[kVertical]) {
          system.addGreaterThan(system.createObjectVariable(&parent->bottom), bottomVariable, 0,
                                Strength::kEquality);
        }
      } else {
        system.addEquality(baselineVariable, topVariable,
                           gone ? baseline.getMargin() : baselineDistance, Strength::kFixed);
      }
    }
    apply(kVertical);
  }

  if (useRatio) {
    if (resolvedRatioSide_ == RatioSide::Vertical) {
      system.addRatio(bottomVariable, topVariable, rightVariable, leftVariable, resolvedRatio_,
                      Strength::kFixed);
    } else {
      system.addRatio(rightVariable, leftVariable, bottomVariable, topVariable, resolvedRatio_,
                      Strength::kFixed);
    }
  }
  if (center.isConnected()) addCenter(system);
  resolved_ = {};
}

bool ConstraintWidget::addResolved(LinearSystem& system, const PerOrientation<bool>& parentWraps) {
  for (const size_t orientation : {kHorizontal, kVertical}) {
    if (!resolved_[orientation]) continue;
    const Int from = position[orientation];
    system.addEquality(&begin(orientation).solverVariable, from);
    system.addEquality(&end(orientation).solverVariable, from + size[orientation]);
    if (orientation == kVertical && baseline.hasDependents()) {
      system.addEquality(&baseline.solverVariable, from + baselineDistance);
    }
    if (parentWraps[orientation]) {
      parent->addWrapVariables(orientation, begin(orientation), end(orientation));
    }
  }
  if (!resolved_[kHorizontal] || !resolved_[kVertical]) return false;
  resolved_ = {};
  return true;
}

void ConstraintWidget::setupDimensionRatio() {
  const bool betweenHorizontally = left.isConnected() && right.isConnected();
  const bool betweenVertically = top.isConnected() && bottom.isConnected();
  const auto makeVertical = [this] {
    resolvedRatio_ = 1 / resolvedRatio_;
    resolvedRatioSide_ = RatioSide::Vertical;
  };
  if (resolvedRatioSide_ == RatioSide::Horizontal && !betweenVertically) {
    resolvedRatioSide_ = RatioSide::Vertical;
  } else if (resolvedRatioSide_ == RatioSide::Vertical && !betweenHorizontally) {
    resolvedRatioSide_ = RatioSide::Horizontal;
  }
  if (resolvedRatioSide_ == RatioSide::Any && betweenHorizontally != betweenVertically) {
    if (betweenVertically) {
      resolvedRatioSide_ = RatioSide::Horizontal;
    } else {
      makeVertical();
    }
  }
  if (resolvedRatioSide_ == RatioSide::Any) {
    if (matchMin[kHorizontal] > 0 && matchMin[kVertical] == 0) {
      resolvedRatioSide_ = RatioSide::Horizontal;
    } else if (matchMin[kHorizontal] == 0 && matchMin[kVertical] > 0) {
      makeVertical();
    }
  }
}

void ConstraintWidget::addCenter(LinearSystem& system) {
  constexpr double kRadiansOfDegree = 0.017453292519943295;
  ConstraintWidget& target = center.getTarget()->owner;
  const auto variable = [&system](ConstraintWidget& widget, ConstraintAnchor::Type type) {
    return system.createObjectVariable(widget.getAnchor(type));
  };
  using Type = ConstraintAnchor::Type;
  SolverVariable* const ownLeft = variable(*this, Type::Left);
  SolverVariable* const ownTop = variable(*this, Type::Top);
  SolverVariable* const ownRight = variable(*this, Type::Right);
  SolverVariable* const ownBottom = variable(*this, Type::Bottom);
  SolverVariable* const targetLeft = variable(target, Type::Left);
  SolverVariable* const targetTop = variable(target, Type::Top);
  SolverVariable* const targetRight = variable(target, Type::Right);
  SolverVariable* const targetBottom = variable(target, Type::Bottom);
  const auto angle = static_cast<float>(static_cast<double>(circleAngle + 90) * kRadiansOfDegree);
  const double radius = center.getMargin();
  system.addAngle(ownTop, ownBottom, targetTop, targetBottom,
                  static_cast<float>(std::sin(static_cast<double>(angle)) * radius));
  system.addAngle(ownLeft, ownRight, targetLeft, targetRight,
                  static_cast<float>(std::cos(static_cast<double>(angle)) * radius));
}

void ConstraintWidget::applyConstraints(LinearSystem& system, Sizing& sizing) {
  const size_t orientation = sizing.orientation;
  ConstraintAnchor& fromAnchor = begin(orientation);
  ConstraintAnchor& toAnchor = end(orientation);
  sizing.from = system.createObjectVariable(&fromAnchor);
  sizing.to = system.createObjectVariable(&toAnchor);
  sizing.fromTarget = system.createObjectVariable(fromAnchor.getTarget());
  sizing.toTarget = system.createObjectVariable(toAnchor.getTarget());
  const bool fromConnected = fromAnchor.isConnected();
  const bool toConnected = toAnchor.isConnected();

  if (sizing.applyPosition) {
    if (!fromConnected && !toConnected && !center.isConnected()) {
      system.addEquality(sizing.from, position[orientation]);
    } else if (fromConnected && !toConnected) {
      system.addEquality(sizing.from, sizing.fromTarget, fromAnchor.getMargin(), Strength::kFixed);
    }
  }
  applySize(system, sizing);

  if (!sizing.applyPosition || sizing.inChain) {
    const int connections =
        (fromConnected ? 1 : 0) + (toConnected ? 1 : 0) + (center.isConnected() ? 1 : 0);
    if (connections >= 2 || !sizing.parentWraps) return;
    system.addGreaterThan(sizing.from, sizing.parentFrom, 0, Strength::kFixed);
    bool applyEnd = true;
    if (orientation == kVertical && baseline.isConnected()) {
      const ConstraintWidget& target = baseline.getTarget()->owner;
      applyEnd = target.dimensionRatio != 0 &&
                 target.behaviour[kHorizontal] == Behaviour::MatchConstraint &&
                 target.behaviour[kVertical] == Behaviour::MatchConstraint;
    }
    if (applyEnd) system.addGreaterThan(sizing.parentTo, sizing.to, 0, Strength::kFixed);
    return;
  }

  if (fromConnected && toConnected) {
    if (!applyBetween(system, sizing)) return;
  } else if (fromConnected) {
    if (sizing.parentWraps && fromAnchor.getTarget()->owner.asBarrier()) {
      sizing.wrapStrength = Strength::kFixed;
    }
  } else if (toConnected) {
    system.addEquality(sizing.to, sizing.toTarget, -toAnchor.getMargin(), Strength::kFixed);
    if (sizing.parentWraps) {
      system.addGreaterThan(sizing.from, sizing.parentFrom, 0, Strength::kEquality);
    }
  }
  if (sizing.parentWraps && sizing.toTarget != sizing.parentTo) {
    system.addGreaterThan(sizing.parentTo, sizing.to, toConnected ? toAnchor.getMargin() : Int(0),
                          sizing.wrapStrength);
  }
}

void ConstraintWidget::applySize(LinearSystem& system, Sizing& sizing) {
  const size_t orientation = sizing.orientation;
  if (sizing.useRatio) sizing.match = MatchStyle::Ratio;
  sizing.min = matchMin[orientation];
  sizing.max = matchMax[orientation];
  sizing.variable = behaviour[orientation] == Behaviour::MatchConstraint &&
                    sizing.match != MatchStyle::RatioResolved;
  if (override_[orientation] != -1) {
    sizing.variable = false;
    sizing.length = override_[orientation];
    override_[orientation] = -1;
  }
  if (visibility == Visibility::Gone) {
    sizing.length = 0;
    sizing.variable = false;
  }

  if (!sizing.variable) {
    if (!sizing.wrapsContent) {
      system.addEquality(sizing.to, sizing.from, sizing.length, Strength::kFixed);
      return;
    }
    system.addEquality(sizing.to, sizing.from, 0, Strength::kHigh);
    if (minSize[orientation] > 0) {
      system.addGreaterThan(sizing.to, sizing.from, minSize[orientation], Strength::kFixed);
    }
    if (maxSize[orientation] < kNoMax) {
      system.addLowerThan(sizing.to, sizing.from, maxSize[orientation], Strength::kFixed);
    }
    return;
  }

  const int connections = (begin(orientation).isConnected() ? 1 : 0) +
                          (end(orientation).isConnected() ? 1 : 0) + (center.isConnected() ? 1 : 0);
  if (connections != 2 && !sizing.useRatio &&
      (sizing.match == MatchStyle::Wrap || sizing.match == MatchStyle::Spread)) {
    sizing.variable = false;
    Int length = max(sizing.min, sizing.length);
    if (sizing.max > 0) length = min(sizing.max, length);
    system.addEquality(sizing.to, sizing.from, length, Strength::kFixed);
    return;
  }

  if (sizing.min == kWrap) sizing.min = sizing.length;
  if (sizing.max == kWrap) sizing.max = sizing.length;
  Int length = sizing.length;
  if (length > 0 && sizing.match != MatchStyle::Wrap) length = 0;
  if (sizing.min > 0) {
    system.addGreaterThan(sizing.to, sizing.from, sizing.min, Strength::kFixed);
    length = max(length, sizing.min);
  }
  if (sizing.max > 0) {
    if (!sizing.parentWraps || sizing.match != MatchStyle::Wrap) {
      system.addLowerThan(sizing.to, sizing.from, sizing.max, Strength::kFixed);
    }
    length = min(length, sizing.max);
  }
  if (sizing.match == MatchStyle::Wrap) {
    if (sizing.parentWraps) {
      system.addEquality(sizing.to, sizing.from, length, Strength::kFixed);
    } else {
      system.addEquality(sizing.to, sizing.from, length, Strength::kEquality);
      system.addLowerThan(sizing.to, sizing.from, length, Strength::kFixed);
    }
  } else if (sizing.match == MatchStyle::Percent) {
    system.addRatio(sizing.to, sizing.from, sizing.parentTo, sizing.parentFrom,
                    matchPercent[orientation], Strength::kFixed);
    if (sizing.parentWraps) sizing.variable = false;
  }
}

bool ConstraintWidget::applyBetween(LinearSystem& system, Sizing& sizing) {
  const size_t orientation = sizing.orientation;
  const ConstraintAnchor& fromAnchor = begin(orientation);
  const ConstraintAnchor& toAnchor = end(orientation);
  const Int fromMargin = fromAnchor.getMargin();
  const Int toMargin = toAnchor.getMargin();
  ConstraintWidget* const fromWidget = &fromAnchor.getTarget()->owner;
  ConstraintWidget* const toWidget = &toAnchor.getTarget()->owner;
  const bool toBarrier = fromWidget->asBarrier() || toWidget->asBarrier();
  const bool toParent = fromWidget == parent || toWidget == parent;
  const bool targetsFinal = sizing.fromTarget->isFinalValue && sizing.toTarget->isFinalValue;

  bool applyBoundsCheck = true;
  bool applyCentering = false;
  bool applyStrongChecks = false;
  bool applyRangeCheck = false;
  int32_t rangeCheckStrength = Strength::kEquality;
  int32_t boundsCheckStrength = Strength::kHighest;
  int32_t centeringStrength = Strength::kBarrier;

  if (!sizing.variable) {
    applyCentering = true;
    applyRangeCheck = true;
    if (targetsFinal) {
      system.addCentering(sizing.from, sizing.fromTarget, fromMargin, bias[orientation],
                          sizing.toTarget, sizing.to, toMargin, Strength::kFixed);
      if (sizing.parentWraps && sizing.toTarget != sizing.parentTo) {
        system.addGreaterThan(sizing.parentTo, sizing.to, toMargin, sizing.wrapStrength);
      }
      return false;
    }
  } else if (sizing.match == MatchStyle::Spread) {
    if (sizing.max == 0 && sizing.min == 0) {
      applyStrongChecks = true;
      rangeCheckStrength = Strength::kFixed;
      boundsCheckStrength = Strength::kFixed;
      if (targetsFinal) {
        system.addEquality(sizing.from, sizing.fromTarget, fromMargin, Strength::kFixed);
        system.addEquality(sizing.to, sizing.toTarget, -toMargin, Strength::kFixed);
        return false;
      }
    } else {
      applyCentering = true;
      boundsCheckStrength = Strength::kEquality;
      applyRangeCheck = true;
    }
    if (toBarrier) boundsCheckStrength = Strength::kHighest;
  } else if (sizing.match == MatchStyle::Percent) {
    applyCentering = true;
    applyRangeCheck = true;
    boundsCheckStrength = toBarrier ? Strength::kHighest : Strength::kEquality;
  } else if (sizing.match == MatchStyle::Wrap) {
    applyCentering = true;
    applyRangeCheck = true;
    rangeCheckStrength = Strength::kFixed;
  } else if (sizing.match == MatchStyle::Ratio) {
    applyCentering = true;
    applyRangeCheck = true;
    applyStrongChecks = true;
    if (resolvedRatioSide_ == RatioSide::Any) {
      rangeCheckStrength = Strength::kFixed;
      boundsCheckStrength = Strength::kEquality;
      if (sizing.oppositeInChain) {
        centeringStrength = sizing.parentWraps ? Strength::kEquality : Strength::kHighest;
      } else {
        centeringStrength = Strength::kFixed;
      }
    } else if (sizing.useRatio) {
      if (sizing.oppositeMatch != MatchStyle::Percent && sizing.oppositeMatch != MatchStyle::Wrap) {
        rangeCheckStrength = Strength::kFixed;
        boundsCheckStrength = Strength::kEquality;
      }
    } else if (sizing.max > 0) {
      boundsCheckStrength = Strength::kEquality;
    } else if (sizing.max == 0 && sizing.min == 0) {
      if (!sizing.oppositeInChain) {
        boundsCheckStrength = Strength::kFixed;
      } else {
        rangeCheckStrength = toParent ? Strength::kEquality : Strength::kHighest;
        boundsCheckStrength = Strength::kHighest;
      }
    }
  }

  if (applyRangeCheck && sizing.fromTarget == sizing.toTarget && fromWidget != parent) {
    applyRangeCheck = false;
    applyBoundsCheck = false;
  }
  if (applyCentering) {
    if (!sizing.variable && behaviour[1 - orientation] != Behaviour::MatchConstraint &&
        !sizing.oppositeInChain && sizing.fromTarget == sizing.parentFrom &&
        sizing.toTarget == sizing.parentTo) {
      centeringStrength = Strength::kFixed;
      rangeCheckStrength = Strength::kFixed;
      applyBoundsCheck = false;
      sizing.parentWraps = false;
    }
    system.addCentering(sizing.from, sizing.fromTarget, fromMargin, bias[orientation],
                        sizing.toTarget, sizing.to, toMargin, centeringStrength);
  }
  if (visibility == Visibility::Gone && !toAnchor.hasDependents()) return false;

  if (applyRangeCheck) {
    if (sizing.parentWraps && sizing.fromTarget != sizing.toTarget && !sizing.variable &&
        toBarrier) {
      rangeCheckStrength = Strength::kBarrier;
    }
    system.addGreaterThan(sizing.from, sizing.fromTarget, fromMargin, rangeCheckStrength);
    system.addLowerThan(sizing.to, sizing.toTarget, -toMargin, rangeCheckStrength);
  }
  if (sizing.parentWraps && inBarrier[orientation] && !toBarrier && toWidget != parent) {
    boundsCheckStrength = Strength::kBarrier;
    rangeCheckStrength = Strength::kBarrier;
    applyBoundsCheck = true;
  }
  if (applyBoundsCheck) {
    if (applyStrongChecks && (!sizing.oppositeInChain || sizing.oppositeParentWraps)) {
      int32_t strength = boundsCheckStrength;
      if (toParent) strength = Strength::kBarrier;
      if (fromWidget->asGuideline() || toWidget->asGuideline() || toBarrier ||
          sizing.oppositeInChain) {
        strength = Strength::kEquality;
      }
      boundsCheckStrength = std::max(strength, boundsCheckStrength);
    }
    if (sizing.parentWraps) {
      boundsCheckStrength = std::min(rangeCheckStrength, boundsCheckStrength);
      if (sizing.useRatio && !sizing.oppositeInChain && toParent) {
        boundsCheckStrength = Strength::kHighest;
      }
    }
    system.addEquality(sizing.from, sizing.fromTarget, fromMargin, boundsCheckStrength);
    system.addEquality(sizing.to, sizing.toTarget, -toMargin, boundsCheckStrength);
  }
  if (sizing.parentWraps) {
    if (sizing.fromTarget != sizing.parentFrom) {
      system.addGreaterThan(sizing.from, sizing.parentFrom, 0, sizing.wrapStrength);
    }
    if (sizing.variable && minSize[orientation] == 0 && sizing.min == 0) {
      system.addGreaterThan(
          sizing.to, sizing.from, 0,
          sizing.match == MatchStyle::Ratio ? Strength::kFixed : sizing.wrapStrength);
    }
  }
  return true;
}

void ConstraintWidget::updateFromSolver(LinearSystem& system) {
  const Int newLeft = system.getObjectVariableValue(left);
  const Int newTop = system.getObjectVariableValue(top);
  const Int newRight = system.getObjectVariableValue(right);
  const Int newBottom = system.getObjectVariableValue(bottom);
  if (newRight - newLeft < 0 || newBottom - newTop < 0 || isLimit(newLeft) || isLimit(newTop) ||
      isLimit(newRight) || isLimit(newBottom)) {
    setFrame(0, 0, 0, 0);
  } else {
    setFrame(newLeft, newTop, newRight, newBottom);
  }
}

void ConstraintWidget::setFrame(Int newLeft, Int newTop, Int newRight, Int newBottom) {
  position = {newLeft, newTop};
  if (visibility == Visibility::Gone) {
    size = {};
    return;
  }
  const PerOrientation<Int> solved{newRight - newLeft, newBottom - newTop};
  for (const size_t orientation : {kHorizontal, kVertical}) {
    Int length = solved[orientation];
    if (behaviour[orientation] == Behaviour::Fixed) length = max(length, size[orientation]);
    setSize(orientation, length);
    if (matchMax[orientation] > 0 && behaviour[orientation] == Behaviour::MatchConstraint) {
      size[orientation] = min(size[orientation], matchMax[orientation]);
    }
    if (length != size[orientation]) override_[orientation] = size[orientation];
  }
}

}  // namespace hydroid::view::constraint
