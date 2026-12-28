// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, requestLayoutDuringLayout() of ViewRootImpl.

#include "LayoutRequests.h"

#include <algorithm>
#include <cstddef>

#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

namespace {

// The innermost one: a view may have another tree laid out in its onLayout().
thread_local LayoutRequests* current = nullptr;

}  // namespace

LayoutRequests::LayoutRequests(View& root) : root_(root), outer_(current) { current = this; }

LayoutRequests::~LayoutRequests() { current = outer_; }

LayoutRequests* LayoutRequests::of(const View& view) {
  if (!current) return nullptr;
  const View* root = &view;
  while (root->getParent()) root = root->getParent();
  for (LayoutRequests* running = current; running; running = running->outer_) {
    if (&running->root_ == root && !running->finished_) return running;
  }
  return nullptr;
}

void LayoutRequests::forget(const View& view) {
  for (LayoutRequests* running = current; running; running = running->outer_) {
    std::replace(running->views_.begin(), running->views_.end(), const_cast<View*>(&view),
                 static_cast<View*>(nullptr));
  }
}

// Whether it was not laid out after it asked. One in a view that is gone has no layout to wait for.
bool LayoutRequests::isWaiting(const View& view) const {
  if (!view.isLayoutRequested()) return false;
  const View* top = &view;
  while (top->getVisibility() != Visibility::Gone) {
    if (!top->getParent()) return top == &root_;
    top = top->getParent();
  }
  return false;
}

void LayoutRequests::finish() {
  finished_ = true;
  for (View*& view : views_) {
    if (view && !isWaiting(*view)) view = nullptr;
  }
  // A request only goes on to those that have none yet.
  for (View* waiting : views_) {
    for (View* view = waiting; view && view->forceLayout_; view = view->parent_) {
      view->forceLayout_ = false;
    }
  }
  // By index, as what hears of it may destroy others.
  for (size_t i = 0; i < views_.size(); ++i) {
    if (views_[i]) views_[i]->requestLayout();
  }
}

LayoutRequests::Request::Request(View& view) : requests_(LayoutRequests::of(view)) {
  if (requests_ && requests_->requesting_) requests_ = nullptr;
  if (!requests_) return;
  requests_->requesting_ = true;
  std::vector<View*>& views = requests_->views_;
  if (std::find(views.begin(), views.end(), &view) == views.end()) views.push_back(&view);
}

LayoutRequests::Request::~Request() {
  if (requests_) requests_->requesting_ = false;
}

}  // namespace hydroid::view
