// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ViewGroup of AOSP's android17-qpr2-release.

#include "hydroid/view/ViewGroup.h"

#include <algorithm>
#include <cstddef>
#include <stdexcept>
#include <utility>

#include "LayoutPass.h"
#include "LayoutRequests.h"
#include "PlacedChildren.h"

namespace hydroid::view {

ViewGroup::~ViewGroup() {
  while (!children_.empty()) detach(children_.size() - 1);
}

View* ViewGroup::getChildAt(int32_t index) const {
  return index < 0 || index >= getChildCount() ? nullptr : children_[static_cast<size_t>(index)];
}

int32_t ViewGroup::indexOfChild(const View* child) const {
  const auto found = std::find(children_.begin(), children_.end(), child);
  return found == children_.end() ? -1 : static_cast<int32_t>(found - children_.begin());
}

View* ViewGroup::findViewTraversal(int32_t id) {
  if (id == getId()) return this;
  for (View* child : children_) {
    if (View* found = child->findViewTraversal(id)) return found;
  }
  return nullptr;
}

void ViewGroup::addView(View* child, int32_t index) {
  if (!child) throw std::invalid_argument("Cannot add a null child view to a ViewGroup");
  addView(child, index,
          child->getLayoutParams() ? child->getLayoutParams() : generateDefaultLayoutParams());
}

void ViewGroup::addView(View* child, int32_t index, std::shared_ptr<LayoutParams> params) {
  if (!child) throw std::invalid_argument("Cannot add a null child view to a ViewGroup");
  if (!params) throw std::invalid_argument("The layout params cannot be null");
  if (child->parent_) {
    throw std::logic_error(
        "The specified child already has a parent. You must call removeView() on the child's "
        "parent first.");
  }
  for (const View* view = this; view; view = view->parent_) {
    if (view == child) throw std::logic_error("Cannot add a view to itself or to one in it");
  }
  if (index > getChildCount()) throw std::out_of_range("The index is above the number of children");

  // One that lays out at once would else do so before the child is in, and what that calls may add
  // it elsewhere or take others out.
  requestOnce([&] { addNewView(*child, index, std::move(params)); });
}

void ViewGroup::addNewView(View& view, int32_t index, std::shared_ptr<LayoutParams> params) {
  View* const child = &view;
  requestLayout();
  if (!checkLayoutParams(*params)) {
    params = generateLayoutParams(params);
    if (!params) throw std::invalid_argument("The layout params cannot be null");
  }
  LayoutPass::keep(std::exchange(child->params_, std::move(params)));
  child->params_->resolveLayoutDirection(child->direction_);
  children_.insert(index < 0 ? children_.end() : children_.begin() + index, child);
  child->parent_ = this;
  const uint64_t running = LayoutRequests::idOf(*this);
  // One that is still new stays so, even if its group takes it out and adds it again.
  const bool isNew = running && child->addedInLayout_ == running && !child->addedInLateMeasure_;
  child->addedInLateMeasure_ = !isNew && LayoutRequests::isMeasuringLate(*this);
  child->addedInLayout_ = running;
  // Its next layout() as a root is not the one that was asked for.
  child->askedByLayout_ = false;
  onViewAdded(*child);
  if (child->isLayoutDirectionInherited()) {
    child->resetRtlProperties();
    // Before the child is measured, as its parent reads its params before that, and a view that is
    // gone is not measured at all. If the direction of this group is still to be resolved, that of
    // the child is resolved with it.
    if (directionResolved_) child->resolveRtlPropertiesIfNeeded();
  }
  // Now that it has a parent, as it is no root that asks the platform for a layout.
  child->requestLayout();
}

void ViewGroup::removeView(View* child) {
  const int32_t index = indexOfChild(child);
  if (index < 0) return;
  detach(static_cast<size_t>(index));
  requestLayout();
}

void ViewGroup::detach(size_t index) {
  View* child = children_[index];
  children_.erase(children_.begin() + static_cast<std::ptrdiff_t>(index));
  child->parent_ = nullptr;
  PlacedChildren::forget(*this, *child);
  // The platform of its own did not hear of a request that it has already.
  if (child->forceLayout_) child->onlyMeasured_ = true;
  LayoutPass::keep(child->params_);
  if (child->isLayoutDirectionInherited()) keepDirection(*child);
  onViewRemoved(*child);
}

// A view that leaves finds out its direction again, with those in it. Until then they keep the one
// their params are resolved for, as resolving them for another one in between would change their
// margins.
void ViewGroup::keepDirection(View& view) {
  view.directionResolved_ = false;
  view.paddingResolved_ = false;
  // One that is being destroyed is no group any more, and has no children.
  auto* group = dynamic_cast<ViewGroup*>(&view);
  if (!group) return;
  for (View* child : group->children_) {
    if (child->isLayoutDirectionInherited()) keepDirection(*child);
  }
}

bool ViewGroup::resolveRtlPropertiesIfNeeded() {
  if (!View::resolveRtlPropertiesIfNeeded()) return false;
  // By index, here and below, as a child may add or remove others.
  for (int32_t i = 0; i < getChildCount(); ++i) {
    View* child = getChildAt(i);
    if (child->isLayoutDirectionInherited()) child->resolveRtlPropertiesIfNeeded();
  }
  return true;
}

void ViewGroup::resetRtlProperties() {
  View::resetRtlProperties();
  for (int32_t i = 0; i < getChildCount(); ++i) {
    View* child = getChildAt(i);
    if (child->isLayoutDirectionInherited()) child->resetRtlProperties();
  }
}

std::shared_ptr<LayoutParams> ViewGroup::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
}

std::shared_ptr<LayoutParams> ViewGroup::generateLayoutParams(
    const std::shared_ptr<LayoutParams>& source) {
  return source;
}

MeasureSpec ViewGroup::getChildMeasureSpec(MeasureSpec spec, Int padding, int32_t dimension) {
  if (dimension >= 0) return MeasureSpec::exactly(dimension);
  const Int size = max(0, spec.size() - padding);
  if (dimension == LayoutParams::kMatchParent) return {size, spec.mode()};
  if (dimension == LayoutParams::kWrapContent) {
    return {size,
            spec.mode() == MeasureSpec::Mode::Exactly ? MeasureSpec::Mode::AtMost : spec.mode()};
  }
  return MeasureSpec::unspecified(0);
}

void ViewGroup::measureChildren(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  for (int32_t i = 0; i < getChildCount(); ++i) {
    View& child = *getChildAt(i);
    if (child.getVisibility() != Visibility::Gone) measureChild(child, widthSpec, heightSpec);
  }
}

void ViewGroup::measureChild(View& child, MeasureSpec widthSpec, MeasureSpec heightSpec) {
  const LayoutParams& params = *child.getLayoutParams();
  child.measure(
      getChildMeasureSpec(widthSpec, getPaddingLeft() + getPaddingRight(), params.width),
      getChildMeasureSpec(heightSpec, getPaddingTop() + getPaddingBottom(), params.height));
}

void ViewGroup::measureChildWithMargins(View& child, MeasureSpec widthSpec, Int widthUsed,
                                        MeasureSpec heightSpec, Int heightUsed) {
  const MarginLayoutParams* params = child.getLayoutParams()->asMargin();
  if (!params) throw std::logic_error("The layout params of the child have no margins");
  child.measure(getChildMeasureSpec(widthSpec,
                                    getPaddingLeft() + getPaddingRight() + params->leftMargin +
                                        params->rightMargin + widthUsed,
                                    params->width),
                getChildMeasureSpec(heightSpec,
                                    getPaddingTop() + getPaddingBottom() + params->topMargin +
                                        params->bottomMargin + heightUsed,
                                    params->height));
}

}  // namespace hydroid::view
