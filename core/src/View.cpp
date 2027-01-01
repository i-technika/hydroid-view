// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, View of AOSP's android17-qpr2-release.

#include "hydroid/view/View.h"

#include <stdexcept>
#include <utility>

#include "LayoutPass.h"
#include "LayoutRequests.h"
#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

namespace {

constexpr int32_t kMeasuredHeightStateShift = 16;

LayoutDirection localeDirection = LayoutDirection::Ltr;

uint64_t pack(int32_t high, int32_t low) {
  return static_cast<uint64_t>(static_cast<uint32_t>(high)) << 32 | static_cast<uint32_t>(low);
}

void forceLayoutOfTree(View& view) {
  view.forceLayout();
  if (const auto* group = dynamic_cast<const ViewGroup*>(&view)) {
    for (int32_t i = 0; i < group->getChildCount(); ++i) forceLayoutOfTree(*group->getChildAt(i));
  }
}

}  // namespace

// Holds what is requested in the tree of a view for as long as requestOnce() makes its change.
class View::OneRequest {
 public:
  explicit OneRequest(View& view) : root_(&view) {
    while (root_->parent_) root_ = root_->parent_;
    if (root_->oneRequest_) {
      root_ = nullptr;
    } else {
      root_->oneRequest_ = this;
    }
  }
  OneRequest(const OneRequest&) = delete;
  OneRequest& operator=(const OneRequest&) = delete;

  void add() { hasRequest_ = true; }
  void forgetRoot() { root_ = nullptr; }

  void done() {
    View* root = std::exchange(root_, nullptr);
    if (!root) return;
    root->oneRequest_ = nullptr;
    // The platform of a parent it got since has heard of it from addView().
    if (hasRequest_ && !root->parent_) root->onRootLayoutRequested();
  }

 private:
  // Null in another one, and once the root is gone.
  View* root_;
  bool hasRequest_ = false;
};

View::~View() {
  LayoutRequests::forget(*this);
  if (oneRequest_) oneRequest_->forgetRoot();
  if (!parent_) return;
  ViewGroup* parent = parent_;
  parent->detach(static_cast<size_t>(parent->indexOfChild(this)));
  parent->requestLayout();
}

void View::setLayoutParams(std::shared_ptr<LayoutParams> params) {
  if (!params) throw std::invalid_argument("The layout params cannot be null");
  // Android would fail at the next layout, on casting them.
  if (parent_ && !parent_->checkLayoutParams(*params)) {
    throw std::invalid_argument("The layout params are not of the kind of the parent");
  }
  LayoutPass::keep(std::exchange(params_, std::move(params)));
  params_->resolveLayoutDirection(direction_);
  if (parent_) {
    parent_->onSetLayoutParams(*this);
    parent_->requestLayout();
  }
  requestLayout();
}

void View::setVisibility(Visibility visibility) {
  if (visibility == visibility_) return;
  const bool goneChanged = visibility == Visibility::Gone || visibility_ == Visibility::Gone;
  visibility_ = visibility;
  if (!goneChanged) return onVisibilityChanged();
  requestOnce([this] {
    // Before the platform hears of it, which may measure the parent at once.
    if (parent_) parent_->onChildGoneChanged(*this);
    // First, as it is not to be left out if the other one throws.
    requestLayout();
    onVisibilityChanged();
  });
}

void View::setMinimumWidth(int32_t width) {
  minWidth_ = width;
  requestLayout();
}

void View::setMinimumHeight(int32_t height) {
  minHeight_ = height;
  requestLayout();
}

void View::setPadding(int32_t left, int32_t top, int32_t right, int32_t bottom) {
  paddingResolved_ = false;
  paddingStart_ = kUndefinedPadding;
  paddingEnd_ = kUndefinedPadding;
  userPaddingLeft_ = left;
  userPaddingRight_ = right;
  setResolvedPadding(left, top, right, bottom);
}

void View::setPaddingRelative(int32_t start, int32_t top, int32_t end, int32_t bottom) {
  paddingResolved_ = false;
  paddingStart_ = start;
  paddingEnd_ = end;
  userPaddingLeft_ = isLayoutRtl() ? end : start;
  userPaddingRight_ = isLayoutRtl() ? start : end;
  setResolvedPadding(userPaddingLeft_, top, userPaddingRight_, bottom);
}

Int View::getPaddingLeft() {
  if (!paddingResolved_) resolvePadding();
  return paddingLeft_;
}

Int View::getPaddingRight() {
  if (!paddingResolved_) resolvePadding();
  return paddingRight_;
}

void View::resolvePadding() {
  const Int left = isLayoutRtl() ? paddingEnd_ : paddingStart_;
  const Int right = isLayoutRtl() ? paddingStart_ : paddingEnd_;
  setResolvedPadding(left != kUndefinedPadding ? left : userPaddingLeft_, paddingTop_,
                     right != kUndefinedPadding ? right : userPaddingRight_, paddingBottom_);
  paddingResolved_ = true;
}

void View::setResolvedPadding(Int left, Int top, Int right, Int bottom) {
  if (paddingLeft_ == left && paddingTop_ == top && paddingRight_ == right &&
      paddingBottom_ == bottom) {
    return;
  }
  paddingLeft_ = left;
  paddingTop_ = top;
  paddingRight_ = right;
  paddingBottom_ = bottom;
  requestLayout();
}

void View::setLayoutDirection(LayoutDirection direction) {
  if (direction == rawDirection_) return;
  rawDirection_ = direction;
  requestOnce([this] {
    resetRtlProperties();
    resolveRtlPropertiesIfNeeded();
    requestLayout();
  });
}

void View::setInheritedLayoutDirection(LayoutDirection direction) {
  // A view that has left a parent still has the direction it had there.
  if (direction == rootDirection_ && direction == direction_) return;
  rootDirection_ = direction;
  if (parent_ || !isLayoutDirectionInherited()) return;
  requestOnce([this] {
    resetRtlProperties();
    resolveRtlPropertiesIfNeeded();
    // All of them, as Android does for a change that comes from the platform: a group may have its
    // children elsewhere now and still be as large. Not before the next measure(), as a layout()
    // that is running would leave some with a request that is never done with, and those in them
    // would not be heard any more.
    forceTree_ = true;
    requestLayout();
  });
}

void View::setLocaleLayoutDirection(LayoutDirection direction) { localeDirection = direction; }

bool View::resolveRtlPropertiesIfNeeded() {
  if (directionResolved_ && paddingResolved_) return false;
  if (!directionResolved_) {
    // The padding may have been resolved for the direction the view had until now.
    if (resolveLayoutDirection()) paddingResolved_ = false;
    if (params_) params_->resolveLayoutDirection(direction_);
  }
  if (!paddingResolved_) resolvePadding();
  onRtlPropertiesChanged(direction_);
  return true;
}

void View::resetRtlProperties() {
  direction_ = LayoutDirection::Ltr;
  directionResolved_ = false;
  paddingResolved_ = false;
}

bool View::resolveLayoutDirection() {
  switch (rawDirection_) {
    case LayoutDirection::Inherit:
      // Left to right for now, and resolved once the parent is.
      if (parent_ && !parent_->directionResolved_) return false;
      direction_ = parent_ ? parent_->direction_ : rootDirection_;
      break;
    case LayoutDirection::Locale: direction_ = localeDirection; break;
    case LayoutDirection::Ltr:
    case LayoutDirection::Rtl: direction_ = rawDirection_; break;
  }
  directionResolved_ = true;
  return true;
}

void View::measure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  const LayoutPass pass;
  const uint64_t key = pack(widthSpec.bits(), heightSpec.bits());
  onlyMeasured_ = false;
  if (!LayoutRequests::isStillNew(*this)) addedInLayout_ = 0;
  // Also if it has got a parent since, which may have the same direction and not tell of it.
  if (std::exchange(forceTree_, false)) forceLayoutOfTree(*this);

  // A view that already has the exact size asked for is not measured again.
  const bool specChanged = widthSpec != oldWidthSpec_ || heightSpec != oldHeightSpec_;
  const bool exactly = widthSpec.mode() == MeasureSpec::Mode::Exactly &&
                       heightSpec.mode() == MeasureSpec::Mode::Exactly;
  const bool matchesSize =
      getMeasuredWidth() == widthSpec.size() && getMeasuredHeight() == heightSpec.size();
  const bool needsLayout = specChanged && (!exactly || !matchesSize);

  if (forceLayout_ || forceMeasure_ || needsLayout) {
    measuredDimensionSet_ = false;
    // It has left a parent of another direction, and what is in it is where that had it.
    if (!parent_ && !directionResolved_ && isLayoutDirectionInherited() &&
        direction_ != rootDirection_) {
      forceLayoutOfTree(*this);
    }
    resolveRtlPropertiesIfNeeded();

    const auto cached =
        forceLayout_ || forceMeasure_ ? measureCache_.end() : measureCache_.find(key);
    if (cached == measureCache_.end()) {
      try {
        onMeasure(widthSpec, heightSpec);
        if (!measuredDimensionSet_) {
          throw std::logic_error("onMeasure() did not call setMeasuredDimension()");
        }
      } catch (...) {
        // Some of the children may have the sizes of these specs already, which the last specs that
        // did not fail would not tell.
        forceLayout();
        // The parents have it as requested too now, and the platform does not know.
        onlyMeasured_ = true;
        throw;
      }
      measureNeededBeforeLayout_ = false;
    } else {
      setMeasuredDimension(static_cast<int32_t>(static_cast<uint32_t>(cached->second >> 32)),
                           static_cast<int32_t>(static_cast<uint32_t>(cached->second)));
      // The children have the sizes of another spec.
      measureNeededBeforeLayout_ = true;
    }
    layoutRequired_ = true;
  }

  oldWidthSpec_ = widthSpec;
  oldHeightSpec_ = heightSpec;
  measureCache_[key] = pack(measuredWidth_, measuredHeight_);
  onlyMeasured_ = true;
}

void View::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  setMeasuredDimension(getDefaultSize(getSuggestedMinimumWidth(), widthSpec),
                       getDefaultSize(getSuggestedMinimumHeight(), heightSpec));
}

void View::setMeasuredDimension(Int width, Int height) {
  measuredWidth_ = width;
  measuredHeight_ = height;
  measuredDimensionSet_ = true;
}

int32_t View::getMeasuredState() const {
  return (measuredWidth_ & kMeasuredStateMask) |
         ((measuredHeight_ >> kMeasuredHeightStateShift) &
          (kMeasuredStateMask >> kMeasuredHeightStateShift));
}

void View::layout(Int left, Int top, Int right, Int bottom) {
  const LayoutPass pass;
  if (parent_) {
    const LayoutRequests::Placing placing(*this);
    return layoutInTree(left, top, right, bottom);
  }
  LayoutRequests requests(*this);
  try {
    layoutInTree(left, top, right, bottom);
    // It got a parent whose layout is running, and that has not measured it yet.
    if (parent_ && addedInLayout_) forceLayout_ = true;
  } catch (...) {
    requests.fail();
    // As after a measure() that failed: the platform hears of the next request.
    forceLayout();
    onlyMeasured_ = true;
    throw;
  }
  requests.finish();
}

void View::layoutInTree(Int left, Int top, Int right, Int bottom) {
  // Another view keeps it for as long as its request, as its sizes stay until that is done with.
  if (!parent_) onlyMeasured_ = false;
  const uint64_t added = addedInLayout_;
  const ViewGroup* const parent = parent_;
  if (measureNeededBeforeLayout_) {
    const LayoutRequests::MeasuringLate late(*this);
    onMeasure(oldWidthSpec_, oldHeightSpec_);
    measureNeededBeforeLayout_ = false;
  }
  const bool changed = setFrame(left, top, right, bottom);
  if (changed || layoutRequired_) {
    onLayout(changed, left, top, right, bottom);
    layoutRequired_ = false;
  }
  // One that was added again in its own layout has yet to be measured, and so has one that went
  // elsewhere, where what is in it may have asked for a layout since.
  if (!LayoutRequests::isKept() && parent_ == parent &&
      (!addedInLayout_ || addedInLayout_ == added)) {
    onlyMeasured_ = false;
    forceLayout_ = false;
    forceMeasure_ = false;
    LayoutRequests::forgetRequestOfRows(*this);
  }
}

bool View::setFrame(Int left, Int top, Int right, Int bottom) {
  if (left_ == left && top_ == top && right_ == right && bottom_ == bottom) return false;
  const Int oldWidth = getWidth();
  const Int oldHeight = getHeight();
  left_ = left;
  top_ = top;
  right_ = right;
  bottom_ = bottom;
  // If something throws from here on, the same frame is no reason to leave onLayout() out later.
  layoutRequired_ = true;
  if (getWidth() != oldWidth || getHeight() != oldHeight) {
    onSizeChanged(getWidth(), getHeight(), oldWidth, oldHeight);
  }
  onFrameChanged();
  return true;
}

void View::requestLayout() {
  const LayoutRequests::Request request(*this);
  forceLayout();
  if (!parent_) {
    onlyMeasured_ = false;
    // The platform hears of it once the layout is done, if that has not seen to it.
    if (!LayoutRequests::of(*this)) tellPlatform();
  } else if (!parent_->isLayoutRequested()) {
    parent_->requestLayout();
  } else {
    View* root = parent_;
    while (root->parent_) root = root->parent_;
    // Here as well it has to wait for the end of a layout.
    if (LayoutRequests::of(*root)) return;
    // Those above know, but the platform may have measured them since, for a size of its own. Once
    // the next layout is done they would take what that gave for the size they have now.
    // Only those: one with no request of its own is not measured again for this, and would take its
    // size in the first of two measures for that of the last. So would one that has yet to get its
    // place in a layout that is running.
    for (View* each = parent_; each != root; each = each->parent_) {
      // Once is enough, as a table goes through all its rows for it.
      if (std::exchange(each->onlyMeasured_, false) && each->forceLayout_) {
        each->clearMeasureCache();
      }
    }
    if (std::exchange(root->onlyMeasured_, false)) {
      if (root->forceLayout_) root->clearMeasureCache();
      root->tellPlatform();
    }
  }
}

void View::tellPlatform() {
  if (oneRequest_) {
    oneRequest_->add();
  } else {
    onRootLayoutRequested();
  }
}

void View::requestOnce(const std::function<void()>& change) {
  OneRequest request(*this);
  try {
    change();
  } catch (...) {
    request.done();
    throw;
  }
  request.done();
}

void View::forceLayout() {
  measureCache_.clear();
  forceLayout_ = true;
}

}  // namespace hydroid::view
