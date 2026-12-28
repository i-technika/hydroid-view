// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Placeholder of ConstraintLayout 2.2.2.

#pragma once

#include <cstdint>

#include "hydroid/view/View.h"

namespace hydroid::view {

// As androidx.constraintlayout.widget.Placeholder: a place in a ConstraintLayout that another child
// of it can be moved to.
class Placeholder : public View {
 public:
  Placeholder() { setVisibility(emptyVisibility_); }

  // The child that comes here, or kNoId.
  void setContentId(int32_t id);
  int32_t getContentId() const { return contentId_; }
  // The one that is here since the last layout, or null.
  View* getContent() const { return content_; }

  // What it is with no content: invisible, unless this says otherwise.
  void setEmptyVisibility(Visibility visibility);
  Visibility getEmptyVisibility() const { return emptyVisibility_; }

 private:
  friend class ConstraintLayout;

  int32_t contentId_ = kNoId;
  View* content_ = nullptr;
  Visibility emptyVisibility_ = Visibility::Invisible;
};

}  // namespace hydroid::view
