// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintAnchor of ConstraintLayout 2.2.2.

#include "ConstraintAnchor.h"

#include <algorithm>

#include "ConstraintWidget.h"

namespace hydroid::view::constraint {
namespace {

void removeFrom(std::vector<ConstraintAnchor*>& anchors, ConstraintAnchor* anchor) {
  anchors.erase(std::remove(anchors.begin(), anchors.end(), anchor), anchors.end());
}

}  // namespace

ConstraintAnchor::~ConstraintAnchor() {
  disconnect();
  for (ConstraintAnchor* anchor : incoming_) anchor->target_ = nullptr;
}

void ConstraintAnchor::disconnect() {
  if (!target_) return;
  removeFrom(target_->dependents_, this);
  removeFrom(target_->incoming_, this);
  target_ = nullptr;
}

void ConstraintAnchor::connect(ConstraintAnchor* anchor, int32_t newMargin, int32_t newGoneMargin) {
  if (!anchor) {
    reset();
    return;
  }
  disconnect();
  anchor->incoming_.push_back(this);
  target_ = anchor;
  anchor->dependents_.push_back(this);
  margin = newMargin;
  goneMargin = newGoneMargin;
}

void ConstraintAnchor::reset() {
  disconnect();
  dependents_.clear();
  margin = 0;
  goneMargin = kNoGoneMargin;
  resetFinalResolution();
}

bool ConstraintAnchor::isValidConnection(const ConstraintAnchor& anchor) const {
  const auto isHorizontal = [](Type side) { return side == Type::Left || side == Type::Right; };
  const auto isVertical = [](Type side) { return side == Type::Top || side == Type::Bottom; };
  if (anchor.type == type) {
    return type != Type::Baseline || (anchor.owner.hasBaseline && owner.hasBaseline);
  }
  switch (type) {
    case Type::Left:
    case Type::Right: return isHorizontal(anchor.type);
    case Type::Top:
    case Type::Bottom: return isVertical(anchor.type);
    case Type::Baseline: return !isHorizontal(anchor.type);
    case Type::Center: return anchor.type != Type::Baseline;
  }
  return false;
}

Int ConstraintAnchor::getMargin() const {
  if (owner.visibility == Visibility::Gone) return 0;
  if (goneMargin != kNoGoneMargin && target_ && target_->owner.visibility == Visibility::Gone) {
    return goneMargin;
  }
  return margin;
}

ConstraintAnchor* ConstraintAnchor::getOpposite() const {
  switch (type) {
    case Type::Left: return &owner.right;
    case Type::Right: return &owner.left;
    case Type::Top: return &owner.bottom;
    case Type::Bottom: return &owner.top;
    case Type::Baseline:
    case Type::Center: break;
  }
  return nullptr;
}

bool ConstraintAnchor::hasCenteredDependents() const {
  return std::any_of(dependents_.begin(), dependents_.end(), [](const ConstraintAnchor* anchor) {
    const ConstraintAnchor* opposite = anchor->getOpposite();
    return opposite && opposite->isConnected();
  });
}

void ConstraintAnchor::setFinalValue(Int value) {
  finalValue_ = value;
  hasFinalValue_ = true;
}

void ConstraintAnchor::resetFinalResolution() {
  finalValue_ = 0;
  hasFinalValue_ = false;
}

}  // namespace hydroid::view::constraint
