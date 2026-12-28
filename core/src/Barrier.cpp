// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Barrier of ConstraintLayout 2.2.2.

#include "hydroid/view/Barrier.h"

#include "constraint/Barrier.h"

namespace hydroid::view {

Barrier::Barrier() : ConstraintHelper(std::make_unique<constraint::Barrier>()) {
  setVisibility(Visibility::Gone);
}

constraint::Barrier& Barrier::barrier() const {
  return static_cast<constraint::Barrier&>(*widget_);
}

void Barrier::setType(Type type) {
  type_ = type;
  requestLayout();
}

void Barrier::setAllowsGoneWidget(bool allows) {
  barrier().allowsGone = allows;
  requestLayout();
}

bool Barrier::getAllowsGoneWidget() const { return barrier().allowsGone; }

void Barrier::setMargin(int32_t margin) {
  barrier().margin = margin;
  requestLayout();
}

int32_t Barrier::getMargin() const { return barrier().margin; }

void Barrier::updatePreLayout(bool isRtl) {
  using Side = constraint::Barrier::Side;
  Side& side = barrier().side;
  switch (type_) {
    case Type::Left: side = Side::Left; return;
    case Type::Right: side = Side::Right; return;
    case Type::Top: side = Side::Top; return;
    case Type::Bottom: side = Side::Bottom; return;
    case Type::Start: side = isRtl ? Side::Right : Side::Left; return;
    case Type::End: side = isRtl ? Side::Left : Side::Right; return;
  }
}

}  // namespace hydroid::view
