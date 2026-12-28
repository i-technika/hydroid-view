// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Barrier of ConstraintLayout 2.2.2.

#pragma once

#include "hydroid/view/ConstraintHelper.h"

namespace hydroid::view {

namespace constraint {
class Barrier;
}

// As androidx.constraintlayout.widget.Barrier: a line at the farthest of one side of those it is
// about, that other children can be connected to.
class Barrier : public ConstraintHelper {
 public:
  enum class Type : int32_t { Left = 0, Right = 1, Top = 2, Bottom = 3, Start = 5, End = 6 };

  Barrier();

  void setType(Type type);
  Type getType() const { return type_; }
  // Whether views that are gone count, as they do unless this says otherwise.
  void setAllowsGoneWidget(bool allows);
  bool getAllowsGoneWidget() const;
  void setMargin(int32_t margin);
  int32_t getMargin() const;

 protected:
  void updatePreLayout(bool isRtl) override;

 private:
  constraint::Barrier& barrier() const;

  Type type_ = Type::Left;
};

}  // namespace hydroid::view
