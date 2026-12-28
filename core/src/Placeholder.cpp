// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Placeholder of ConstraintLayout 2.2.2.

#include "hydroid/view/Placeholder.h"

#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

void Placeholder::setContentId(int32_t id) {
  if (id == contentId_) return;
  if (content_) content_->setVisibility(Visibility::Visible);
  content_ = nullptr;
  contentId_ = id;
  // Until the next layout.
  View* content = getParent() ? getParent()->findViewById(id) : nullptr;
  if (content && content != this) content->setVisibility(Visibility::Gone);
  requestLayout();
}

void Placeholder::setEmptyVisibility(Visibility visibility) {
  emptyVisibility_ = visibility;
  requestLayout();
}

}  // namespace hydroid::view
