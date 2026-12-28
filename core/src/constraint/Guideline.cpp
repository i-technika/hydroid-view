// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Guideline and Direct of ConstraintLayout 2.2.2.

#include "Guideline.h"

#include "ConstraintWidgetContainer.h"
#include "FloatMath.h"

namespace hydroid::view::constraint {

ConstraintAnchor* Guideline::getAnchor(ConstraintAnchor::Type type) {
  switch (type) {
    case ConstraintAnchor::Type::Left:
    case ConstraintAnchor::Type::Right: return orientation_ == kVerticalLine ? anchor_ : nullptr;
    case ConstraintAnchor::Type::Top:
    case ConstraintAnchor::Type::Bottom: return orientation_ == kHorizontalLine ? anchor_ : nullptr;
    case ConstraintAnchor::Type::Baseline:
    case ConstraintAnchor::Type::Center: break;
  }
  return nullptr;
}

void Guideline::setOrientation(int32_t orientation) {
  orientation_ = orientation;
  anchor_ = orientation == kVerticalLine ? &left : &top;
  sides.fill(anchor_);
}

void Guideline::setBegin(int32_t value) {
  if (value <= -1) return;
  begin_ = value;
  end_ = -1;
  percent_ = -1;
}

void Guideline::setEnd(int32_t value) {
  if (value <= -1) return;
  begin_ = -1;
  end_ = value;
  percent_ = -1;
}

void Guideline::setPercent(float value) {
  if (!(value > -1)) return;
  begin_ = -1;
  end_ = -1;
  percent_ = value;
}

void Guideline::resolve(const ConstraintWidgetContainer& container) {
  Int value;
  if (begin_ != -1) {
    value = begin_;
  } else if (!container.isResolved(axis())) {
    return;
  } else if (end_ != -1) {
    value = container.getSize(axis()) - end_;
  } else {
    value = Int::fromFloat(0.5f + percent_ * toFloat(container.getSize(axis())));
  }
  anchor_->setFinalValue(value);
  resolved_ = true;
}

void Guideline::addToSolver(LinearSystem& system) {
  if (!parent) return;
  SolverVariable* const guide = system.createObjectVariable(anchor_);
  SolverVariable* const parentFrom = system.createObjectVariable(&parent->begin(axis()));
  SolverVariable* const parentTo = system.createObjectVariable(&parent->end(axis()));
  const bool resolved = resolved_ && anchor_->hasFinalValue();
  if (resolved) {
    system.addEquality(guide, anchor_->getFinalValue());
    resolved_ = false;
  } else if (begin_ != -1) {
    system.addEquality(guide, parentFrom, begin_, Strength::kFixed);
  } else if (end_ != -1) {
    system.addEquality(guide, parentTo, -Int(end_), Strength::kFixed);
  } else if (percent_ != -1) {
    system.addPercent(guide, parentTo, percent_);
  }
  if (parent->behaviour[axis()] != Behaviour::WrapContent) return;
  if (begin_ != -1) {
    system.addGreaterThan(parentTo, guide, 0, Strength::kEquality);
  } else if (end_ != -1) {
    system.addGreaterThan(guide, parentFrom, 0, Strength::kEquality);
    system.addGreaterThan(parentTo, guide, 0, Strength::kEquality);
  }
}

void Guideline::updateFromSolver(LinearSystem& system) {
  if (!parent) return;
  const Int value = system.getObjectVariableValue(*anchor_);
  const size_t along = orientation_ == kVerticalLine ? kVertical : kHorizontal;
  const size_t across = 1 - along;
  position[along] = 0;
  position[across] = value;
  setSize(along, parent->getSize(along));
  setSize(across, 0);
}

}  // namespace hydroid::view::constraint
