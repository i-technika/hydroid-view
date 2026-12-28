// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Guideline of ConstraintLayout 2.2.2.

#include "hydroid/view/Guideline.h"

#include <stdexcept>

namespace hydroid::view {

template <typename T>
void Guideline::setGuide(T ConstraintLayout::LayoutParams::* guide, T value) {
  auto* params = dynamic_cast<ConstraintLayout::LayoutParams*>(getLayoutParams().get());
  if (!params) throw std::logic_error("The guideline has no layout params of a ConstraintLayout");
  if (params->*guide == value) return;
  params->*guide = value;
  setLayoutParams(getLayoutParams());
}

void Guideline::setGuidelineBegin(int32_t margin) {
  setGuide(&ConstraintLayout::LayoutParams::guideBegin, margin);
}

void Guideline::setGuidelineEnd(int32_t margin) {
  setGuide(&ConstraintLayout::LayoutParams::guideEnd, margin);
}

void Guideline::setGuidelinePercent(float ratio) {
  setGuide(&ConstraintLayout::LayoutParams::guidePercent, ratio);
}

}  // namespace hydroid::view
