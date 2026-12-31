// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, requestLayoutDuringLayout() of ViewRootImpl.

#include "LayoutRequests.h"

#include <algorithm>
#include <cstddef>
#include <unordered_set>
#include <utility>

#include "hydroid/view/TableLayout.h"

namespace hydroid::view {

namespace {

// The innermost one: a view may have another tree laid out in its onLayout().
thread_local LayoutRequests* current = nullptr;
thread_local uint64_t lastId = 0;

}  // namespace

LayoutRequests::LayoutRequests(View& root)
    : root_(root),
      outer_(current),
      id_(++lastId),
      isSecond_(std::exchange(root.askedByLayout_, false)) {
  current = this;
}

LayoutRequests::~LayoutRequests() { current = outer_; }

LayoutRequests* LayoutRequests::of(const View& view) {
  for (LayoutRequests* running = current; running; running = running->outer_) {
    if (running->finished_) continue;
    // The root may have got a parent meanwhile.
    for (const View* each = &view; each; each = each->getParent()) {
      if (each == &running->root_) return running;
    }
  }
  return nullptr;
}

uint64_t LayoutRequests::idOf(const View& view) {
  const LayoutRequests* running = of(view);
  return running ? running->id_ : 0;
}

bool LayoutRequests::isKept() { return current && current->keeping_; }

void LayoutRequests::forget(const View& view) {
  for (LayoutRequests* running = current; running; running = running->outer_) {
    std::replace(running->views_.begin(), running->views_.end(), const_cast<View*>(&view),
                 static_cast<View*>(nullptr));
  }
}

bool LayoutRequests::hasRequestOf(const View& view) const {
  return std::find(views_.begin(), views_.end(), &view) != views_.end();
}

// Where the views begin that still have the request of `view`, even if it was laid out since and
// only those around it have it. Null if it is not in this tree any more. In a view that is gone it
// stays as it is, and goes on as that is shown.
View* LayoutRequests::startOfRequest(View& view) const {
  View* start = &view;
  for (View* each = &view; each; each = each->getParent()) {
    const bool isGone = each->getVisibility() == Visibility::Gone;
    if (each == &root_) return isGone ? nullptr : start;
    if (isGone) {
      start = each->getParent();
    } else if (start != &view && each->addedInLayout_ == id_) {
      // This one asks again itself, and those in it have requests from before the layout too.
      start = each;
    }
  }
  return nullptr;
}

void LayoutRequests::forgetRequestOfRows(View& view) {
  const auto* table = dynamic_cast<const TableLayout*>(&view);
  if (!table || isKept()) return;
  const LayoutRequests* running = of(view);
  for (int32_t i = 0; i < table->getChildCount(); ++i) {
    View& row = *table->getChildAt(i);
    // Those that had no place in this layout need the next one.
    if (row.getVisibility() == Visibility::Gone || row.layoutRequired_ || row.addedInLayout_) {
      continue;
    }
    if (running && running->hasRequestOf(row)) continue;
    if (std::exchange(row.forceLayout_, false)) row.forceMeasure_ = true;
    forgetRequestOfRows(row);
  }
}

void LayoutRequests::finish() {
  finished_ = true;
  requestAgain();
}

void LayoutRequests::fail() { requestAgain(); }

void LayoutRequests::requestAgain() {
  std::vector<View*> starts;
  for (View*& view : views_) {
    View* start = view ? startOfRequest(*view) : nullptr;
    // It was laid out since. That is the answer even if it was not measured, except in a layout
    // that another one asked for.
    const bool isAnswered = start && !view->isLayoutRequested() && (!isSecond_ || start != view);
    if (!finished_ && start && (start != view || isAnswered)) {
      // After a layout that failed, those around one that is gone or done may still be waiting for
      // theirs, and nothing would ask them again. Some above them may be done, and would keep the
      // next layout from them.
      for (View* each = start; each; each = each->parent_) {
        each->forceLayout();
        if (each == &root_) break;
      }
      start = nullptr;
    }
    starts.push_back(start);
    if (view && start != view && view->isLayoutRequested()) {
      // Those around it may have been laid out since. They would not measure it once they are shown
      // or in a layout again.
      for (View* each = view->parent_; each && each != start && each != &root_;
           each = each->parent_) {
        each->forceLayout();
        // It is in another tree now, whose platform does not hear of this.
        if (!each->parent_) each->onlyMeasured_ = true;
      }
    }
    if (start != view || isAnswered) view = nullptr;
  }
  // A request only goes on to those that have none yet. Some above one that has none may still have
  // theirs, if it was laid out again after it asked.
  std::unordered_set<const View*> done;
  for (View* start : starts) {
    for (View* view = start; view; view = view->parent_) {
      if (!done.insert(view).second) break;
      // It may have it for another view, which waits since before this layout.
      if (std::exchange(view->forceLayout_, false)) view->forceMeasure_ = true;
      forgetRequestOfRows(*view);
      if (view == &root_) break;
    }
  }
  // The root has another direction since, and what has its place already is where the old one had
  // it.
  if (finished_ && root_.forceTree_ && !root_.parent_ && !hasRequestOf(root_)) {
    views_.push_back(&root_);
  }
  // Before the requests, as the platform may lay out at once.
  if (finished_ && !isSecond_ && !root_.parent_) {
    root_.askedByLayout_ =
        std::any_of(views_.begin(), views_.end(), [](const View* view) { return view; });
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
  if (!requests_->hasRequestOf(view)) requests_->views_.push_back(&view);
}

LayoutRequests::Request::~Request() {
  if (requests_) requests_->requesting_ = false;
}

LayoutRequests::Placing::Placing(const View& view) {
  if (!view.addedInLayout_ || isKept()) return;
  LayoutRequests* running = of(view);
  if (!running || running != current || running->id_ != view.addedInLayout_) return;
  requests_ = running;
  requests_->keeping_ = true;
}

LayoutRequests::Placing::~Placing() {
  if (requests_) requests_->keeping_ = false;
}

LayoutRequests::MeasuringLate::MeasuringLate(const View& view)
    : requests_(of(view)), wasLate_(requests_ && requests_->measuringLate_) {
  if (requests_) requests_->measuringLate_ = true;
}

LayoutRequests::MeasuringLate::~MeasuringLate() {
  if (requests_) requests_->measuringLate_ = wasLate_;
}

bool LayoutRequests::isMeasuringLate(const View& view) {
  const LayoutRequests* running = of(view);
  return running && running->measuringLate_;
}

bool LayoutRequests::isStillNew(const View& view) {
  if (!view.addedInLayout_ || view.addedInLateMeasure_) return false;
  return isMeasuringLate(view) && idOf(view) == view.addedInLayout_;
}

}  // namespace hydroid::view
