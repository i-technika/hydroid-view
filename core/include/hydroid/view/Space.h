// Copyright (C) 2011 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Space of AOSP's android17-qpr2-release.

#pragma once

#include "hydroid/view/View.h"

namespace hydroid::view {

// As android.widget.Space: a gap between views, which draws nothing. Unlike a View it is no larger
// than its minimum size where it could be.
class Space : public View {
 public:
  Space() { setVisibility(Visibility::Invisible); }

 protected:
  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override {
    setMeasuredDimension(resolveSize(getSuggestedMinimumWidth(), widthSpec),
                         resolveSize(getSuggestedMinimumHeight(), heightSpec));
  }
};

}  // namespace hydroid::view
