// Copyright (C) 2008 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ViewStub of AOSP's android17-qpr2-release.

#pragma once

#include "hydroid/view/View.h"

namespace hydroid::view {

// As android.view.ViewStub: the place of a view that is only made when it is needed. It has no size
// and is gone. The platform makes the view and puts it in this one's place.
class ViewStub : public View {
 public:
  ViewStub() { setVisibility(Visibility::Gone); }

 protected:
  void onMeasure(MeasureSpec, MeasureSpec) override { setMeasuredDimension(0, 0); }
};

}  // namespace hydroid::view
