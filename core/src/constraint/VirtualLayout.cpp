// Copyright (C) 2019 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, VirtualLayout of ConstraintLayout 2.2.2.

#include "VirtualLayout.h"

#include "ConstraintWidgetContainer.h"

namespace hydroid::view::constraint {

void VirtualLayout::setPaddingStart(Int value) {
  paddingStart_ = value;
  paddingLeft_ = value;
  paddingRight_ = value;
}

void VirtualLayout::applyRtl(bool isRtl) {
  if (paddingStart_ <= 0 && paddingEnd_ <= 0) return;
  paddingLeft_ = isRtl ? paddingEnd_ : paddingStart_;
  paddingRight_ = isRtl ? paddingStart_ : paddingEnd_;
}

bool VirtualLayout::measureChildren() {
  if (!parent) return false;
  for (ConstraintWidget* widget : widgets) {
    if (widget->asGuideline()) continue;
    PerOrientation<Behaviour> behaviours = widget->behaviour;
    bool sizedByConstraints = true;
    for (const size_t orientation : {kHorizontal, kVertical}) {
      if (behaviours[orientation] != Behaviour::MatchConstraint) {
        sizedByConstraints = false;
        continue;
      }
      if (widget->matchStyle[orientation] == MatchStyle::Wrap) sizedByConstraints = false;
      behaviours[orientation] = Behaviour::WrapContent;
    }
    if (sizedByConstraints) continue;
    measureWidget(*widget, behaviours[kHorizontal], widget->getWidth(), behaviours[kVertical],
                  widget->getHeight());
  }
  return true;
}

void VirtualLayout::measureWidget(ConstraintWidget& widget, Behaviour horizontal, Int width,
                                  Behaviour vertical, Int height) {
  Measure measure;
  measure.behaviour = {horizontal, vertical};
  measure.size = {width, height};
  parent->measurer.measure(widget, measure);
  widget.setSize(kHorizontal, measure.measuredSize[kHorizontal]);
  widget.setSize(kVertical, measure.measuredSize[kVertical]);
  widget.setBaselineDistance(measure.measuredBaseline);
}

}  // namespace hydroid::view::constraint
