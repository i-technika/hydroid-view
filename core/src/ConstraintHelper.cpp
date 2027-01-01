// Copyright (C) 2021 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintHelper and Group of ConstraintLayout 2.2.2.

#include "hydroid/view/ConstraintHelper.h"

#include <algorithm>
#include <utility>

#include "constraint/HelperWidget.h"
#include "hydroid/view/ConstraintLayout.h"

namespace hydroid::view {

namespace {

// Also ends as a view throws. The helper has to be there still for that.
struct Applying {
  explicit Applying(std::shared_ptr<bool>& of) : applying(of) {
    applying = std::make_shared<bool>(true);
    helper = applying;
  }
  ~Applying() {
    if (isThere()) applying = nullptr;
  }
  Applying(const Applying&) = delete;
  Applying& operator=(const Applying&) = delete;

  bool isThere() const { return !helper.expired(); }

  std::shared_ptr<bool>& applying;
  std::weak_ptr<bool> helper;
};

}  // namespace

ConstraintHelper::ConstraintHelper(std::unique_ptr<constraint::HelperWidget> widget)
    : widget_(std::move(widget)) {}

ConstraintHelper::~ConstraintHelper() = default;

void ConstraintHelper::setReferencedIds(const std::vector<int32_t>& ids) {
  ids_.clear();
  for (const int32_t id : ids) addId(id);
  requestLayout();
}

bool ConstraintHelper::containsId(int32_t id) const {
  return std::find(ids_.begin(), ids_.end(), id) != ids_.end();
}

void ConstraintHelper::addView(const View& view) {
  if (view.getId() == kNoId || !view.getParent()) return;
  addId(view.getId());
  requestLayout();
}

int32_t ConstraintHelper::removeView(const View& view) {
  const auto found = std::find(ids_.begin(), ids_.end(), view.getId());
  if (found == ids_.end()) return -1;
  const auto index = static_cast<int32_t>(found - ids_.begin());
  ids_.erase(found);
  requestLayout();
  return index;
}

void ConstraintHelper::addId(int32_t id) {
  if (id != getId() && id != kNoId) ids_.push_back(id);
}

void ConstraintHelper::applyVisibility() {
  // Two groups may be about each other.
  if (applying_) return;
  const Applying applying(applying_);
  // A copy, as a view may change what this is about, or have this leave or be destroyed.
  const std::vector<int32_t> ids = ids_;
  for (const int32_t id : ids) {
    const auto* layout = dynamic_cast<const ConstraintLayout*>(getParent());
    View* view = layout ? layout->getViewById(id) : nullptr;
    if (view && view != this) view->setVisibility(getVisibility());
    if (!applying.isThere()) return;
  }
}

Group::Group() : ConstraintHelper(nullptr) {}

void Group::setVisibility(Visibility visibility) {
  ConstraintHelper::setVisibility(visibility);
  applyVisibility();
}

}  // namespace hydroid::view
