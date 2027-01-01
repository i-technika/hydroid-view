// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Guideline of ConstraintLayout 2.2.2.

#pragma once

#include <cstdint>

#include "hydroid/view/ConstraintLayout.h"

namespace hydroid::view {

// As androidx.constraintlayout.widget.Guideline: a line across a ConstraintLayout, that other
// children can be connected to. Where it is and which way it goes is in its layout params. It is
// always gone.
class Guideline : public View {
 public:
  Guideline() { View::setVisibility(Visibility::Gone); }

  void setVisibility(Visibility) override {}

  // It needs params of a ConstraintLayout for these. A percent goes before the begin, and that
  // before the end; -1 is none.
  void setGuidelineBegin(int32_t margin);
  void setGuidelineEnd(int32_t margin);
  void setGuidelinePercent(float ratio);

 protected:
  void onMeasure(MeasureSpec, MeasureSpec) override { setMeasuredDimension(0, 0); }

 private:
  template <typename T>
  void setGuide(T ConstraintLayout::LayoutParams::* guide, T value);
};

}  // namespace hydroid::view
