// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, RelativeLayout of AOSP's android17-qpr2-release.

#include "hydroid/view/RelativeLayout.h"

#include <algorithm>
#include <cstddef>
#include <iterator>
#include <limits>
#include <stdexcept>
#include <unordered_map>

#include "PlacedChildren.h"

namespace hydroid::view {

namespace {

using Rule = RelativeLayout::Rule;

constexpr Rule kVerticalRules[] = {
    RelativeLayout::kAbove,    RelativeLayout::kBelow,       RelativeLayout::kAlignBaseline,
    RelativeLayout::kAlignTop, RelativeLayout::kAlignBottom,
};
constexpr Rule kHorizontalRules[] = {
    RelativeLayout::kLeftOf,     RelativeLayout::kRightOf,  RelativeLayout::kAlignLeft,
    RelativeLayout::kAlignRight, RelativeLayout::kStartOf,  RelativeLayout::kEndOf,
    RelativeLayout::kAlignStart, RelativeLayout::kAlignEnd,
};

constexpr int32_t kNotSet = std::numeric_limits<int32_t>::min();
// The width a layout from right to left starts with where it has none.
constexpr int32_t kDefaultWidth = 0x00010000;

// As ResourceId.isValid.
bool isResourceId(int32_t id) {
  return id != -1 && (id & static_cast<int32_t>(0xff000000)) != 0 && (id & 0x00ff0000) != 0;
}

}  // namespace

RelativeLayout::LayoutParams::LayoutParams(const view::LayoutParams& source)
    : MarginLayoutParams(source) {
  const auto* same = dynamic_cast<const LayoutParams*>(&source);
  if (!same) return;
  alignWithParent = same->alignWithParent;
  rules_ = same->rules_;
  initialRules_ = same->initialRules_;
  rulesChanged_ = same->rulesChanged_;
}

void RelativeLayout::LayoutParams::addRule(Rule rule, int32_t subject) {
  // The rule for the left or the right that came of it has to go as well.
  if (rule >= kStartOf && initialRules_[rule] != 0 && subject == 0) needsLayoutResolution_ = true;
  rules_[rule] = subject;
  initialRules_[rule] = subject;
  rulesChanged_ = true;
}

bool RelativeLayout::LayoutParams::hasRelativeRules() const {
  return std::any_of(initialRules_.begin() + kStartOf, initialRules_.end(),
                     [](int32_t subject) { return subject != 0; });
}

void RelativeLayout::LayoutParams::resolveRules(LayoutDirection direction) {
  rules_ = initialRules_;
  // Either of the relative rules takes the place of both of the others.
  const auto resolve = [this, direction](size_t start, size_t end, size_t left, size_t right) {
    if (rules_[start] == 0 && rules_[end] == 0) return;
    const bool rtl = direction == LayoutDirection::Rtl;
    rules_[left] = rules_[rtl ? end : start];
    rules_[right] = rules_[rtl ? start : end];
    rules_[start] = 0;
    rules_[end] = 0;
  };
  resolve(kAlignStart, kAlignEnd, kAlignLeft, kAlignRight);
  resolve(kStartOf, kEndOf, kLeftOf, kRightOf);
  resolve(kAlignParentStart, kAlignParentEnd, kAlignParentLeft, kAlignParentRight);
  rulesChanged_ = false;
  needsLayoutResolution_ = false;
}

void RelativeLayout::LayoutParams::resolveLayoutDirection(LayoutDirection direction) {
  if ((needsLayoutResolution_ || hasRelativeRules()) &&
      (rulesChanged_ || direction != getLayoutDirection())) {
    resolveRules(direction);
  }
  MarginLayoutParams::resolveLayoutDirection(direction);
}

RelativeLayout::LayoutParams& RelativeLayout::paramsOf(const View& child) {
  return static_cast<LayoutParams&>(*child.getLayoutParams());
}

std::shared_ptr<view::LayoutParams> RelativeLayout::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
}

std::shared_ptr<view::LayoutParams> RelativeLayout::generateLayoutParams(
    const std::shared_ptr<view::LayoutParams>& source) {
  return std::make_shared<LayoutParams>(*source);
}

bool RelativeLayout::checkLayoutParams(const view::LayoutParams& params) const {
  return dynamic_cast<const LayoutParams*>(&params) != nullptr;
}

void RelativeLayout::setGravity(int32_t gravity) {
  if (gravity == gravity_) return;
  if ((gravity & gravity::kRelativeHorizontalMask) == 0) gravity |= gravity::kStart;
  if ((gravity & gravity::kVerticalMask) == 0) gravity |= gravity::kTop;
  gravity_ = gravity;
  requestLayout();
}

int32_t RelativeLayout::getBaseline() {
  return baselineView_ ? baselineView_->getBaseline() : ViewGroup::getBaseline();
}

void RelativeLayout::requestLayout() {
  // Before the platform hears of it, which may measure this layout at once.
  dirtyHierarchy_ = true;
  // One that has left may be gone.
  if (indexOfChild(baselineView_) < 0) baselineView_ = nullptr;
  ViewGroup::requestLayout();
}

// What comes before the child is in, as making params of its own for it, may measure this layout.
void RelativeLayout::onViewAdded(View&) { dirtyHierarchy_ = true; }

void RelativeLayout::onViewRemoved(View& child) {
  for (std::vector<View*>* sorted : {&sortedHorizontalChildren_, &sortedVerticalChildren_}) {
    std::replace(sorted->begin(), sorted->end(), &child, static_cast<View*>(nullptr));
  }
}

View* RelativeLayout::findKeyChild(int32_t id) const {
  if (id == kNoId) return nullptr;
  for (int32_t i = getChildCount() - 1; i >= 0; --i) {
    if (getChildAt(i)->getId() == id) return getChildAt(i);
  }
  return nullptr;
}

// Each child after those it has rules about.
std::vector<View*> RelativeLayout::sortChildren(const Rule* rules, size_t ruleCount) const {
  struct Node {
    std::vector<View*> dependents;
    // The ids that are still to come.
    std::vector<int32_t> dependencies;
  };
  std::unordered_map<const View*, Node> nodes;
  std::vector<View*> roots;
  for (int32_t i = 0; i < getChildCount(); ++i) {
    View* child = getChildAt(i);
    Node& node = nodes[child];
    for (size_t j = 0; j < ruleCount; ++j) {
      const int32_t id = paramsOf(*child).getRule(rules[j]);
      if (id <= 0 && !isResourceId(id)) continue;
      const View* dependency = findKeyChild(id);
      if (!dependency || dependency == child) continue;
      if (std::find(node.dependencies.begin(), node.dependencies.end(), id) !=
          node.dependencies.end()) {
        continue;
      }
      node.dependencies.push_back(id);
      nodes[dependency].dependents.push_back(child);
    }
    if (node.dependencies.empty()) roots.push_back(child);
  }

  std::vector<View*> sorted;
  sorted.reserve(nodes.size());
  while (!roots.empty()) {
    View* view = roots.back();
    roots.pop_back();
    sorted.push_back(view);
    for (View* dependent : nodes[view].dependents) {
      std::vector<int32_t>& left = nodes[dependent].dependencies;
      left.erase(std::remove(left.begin(), left.end(), view->getId()), left.end());
      if (left.empty()) roots.push_back(dependent);
    }
  }
  if (sorted.size() < nodes.size()) {
    throw std::logic_error("Circular dependencies cannot exist in RelativeLayout");
  }
  return sorted;
}

void RelativeLayout::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  if (dirtyHierarchy_) {
    sortedVerticalChildren_ = sortChildren(kVerticalRules, std::size(kVerticalRules));
    sortedHorizontalChildren_ = sortChildren(kHorizontalRules, std::size(kHorizontalRules));
    // Only now, as either may fail.
    dirtyHierarchy_ = false;
  }

  const PlacedChildren horizontalChildren(*this, sortedHorizontalChildren_);
  const PlacedChildren verticalChildren(*this, sortedVerticalChildren_);

  Int myWidth = widthSpec.mode() != MeasureSpec::Mode::Unspecified ? widthSpec.size() : -1;
  const Int myHeight = heightSpec.mode() != MeasureSpec::Mode::Unspecified ? heightSpec.size() : -1;
  const bool isWrapContentWidth = widthSpec.mode() != MeasureSpec::Mode::Exactly;
  const bool isWrapContentHeight = heightSpec.mode() != MeasureSpec::Mode::Exactly;
  Int width = isWrapContentWidth ? Int(0) : myWidth;
  Int height = isWrapContentHeight ? Int(0) : myHeight;

  const int32_t horizontal = gravity_ & gravity::kRelativeHorizontalMask;
  const bool horizontalGravity = horizontal != gravity::kStart && horizontal != 0;
  const int32_t vertical = gravity_ & gravity::kVerticalMask;
  const bool verticalGravity = vertical != gravity::kTop && vertical != 0;
  const View* ignore =
      horizontalGravity || verticalGravity ? findViewById(ignoreGravity_) : nullptr;

  Int left = std::numeric_limits<int32_t>::max();
  Int top = std::numeric_limits<int32_t>::max();
  Int right = std::numeric_limits<int32_t>::min();
  Int bottom = std::numeric_limits<int32_t>::min();
  bool offsetHorizontalAxis = false;
  bool offsetVerticalAxis = false;

  const LayoutDirection direction = getLayoutDirection();
  // The children are placed from the right, and moved once the width is known.
  if (isLayoutRtl() && myWidth == -1) myWidth = kDefaultWidth;

  for (View* child : horizontalChildren) {
    if (!child || child->getVisibility() == Visibility::Gone) continue;
    LayoutParams& params = paramsOf(*child);
    applyHorizontalSizeRules(params, myWidth, params.getRules(direction));
    measureChildHorizontal(*child, params, myWidth, myHeight);
    if (positionChildHorizontal(*child, params, myWidth, isWrapContentWidth)) {
      offsetHorizontalAxis = true;
    }
  }

  for (View* const& entry : verticalChildren) {
    View* const child = entry;
    if (!child || child->getVisibility() == Visibility::Gone) continue;
    LayoutParams& params = paramsOf(*child);
    applyVerticalSizeRules(params, myHeight, child->getBaseline());
    // It asks another child for its baseline, which may take this one out.
    if (!entry) continue;
    measureChildAt(*child, params, myWidth, myHeight);
    if (positionChildVertical(*child, params, myHeight, isWrapContentHeight)) {
      offsetVerticalAxis = true;
    }

    if (isWrapContentWidth) {
      width = max(width, isLayoutRtl() ? myWidth - params.left_ + params.leftMargin
                                       : params.right_ + params.rightMargin);
    }
    if (isWrapContentHeight) height = max(height, params.bottom_ + params.bottomMargin);

    if (child != ignore || verticalGravity) {
      left = min(left, params.left_ - params.leftMargin);
      top = min(top, params.top_ - params.topMargin);
    }
    if (child != ignore || horizontalGravity) {
      right = max(right, params.right_ + params.rightMargin);
      bottom = max(bottom, params.bottom_ + params.bottomMargin);
    }
  }

  // The baseline is that of the child nearest to the top, and of those to the left.
  baselineView_ = nullptr;
  const LayoutParams* baselineParams = nullptr;
  for (View* child : verticalChildren) {
    if (!child || child->getVisibility() == Visibility::Gone) continue;
    const LayoutParams& params = paramsOf(*child);
    if (baselineParams) {
      const Int below = params.top_ - baselineParams->top_;
      if ((below != 0 ? below : params.left_ - baselineParams->left_) >= 0) continue;
    }
    baselineView_ = child;
    baselineParams = &params;
  }

  const view::LayoutParams* ownParams = getLayoutParams().get();
  if (isWrapContentWidth) {
    width += getPaddingRight();
    if (ownParams && ownParams->width >= 0) width = max(width, ownParams->width);
    width = max(width, getSuggestedMinimumWidth());
    width = resolveSizeAndState(width, widthSpec, 0) & kMeasuredSizeMask;

    if (offsetHorizontalAxis) {
      for (View* child : verticalChildren) {
        if (!child || child->getVisibility() == Visibility::Gone) continue;
        LayoutParams& params = paramsOf(*child);
        const Rules& rules = params.getRules(direction);
        const Int childWidth = child->getMeasuredWidth();
        if (rules[kCenterInParent] != 0 || rules[kCenterHorizontal] != 0) {
          params.left_ = (width - childWidth) / 2;
          params.right_ = params.left_ + childWidth;
        } else if (rules[kAlignParentRight] != 0) {
          params.left_ = width - getPaddingRight() - childWidth;
          params.right_ = params.left_ + childWidth;
        }
      }
    }
  }

  if (isWrapContentHeight) {
    height += getPaddingBottom();
    if (ownParams && ownParams->height >= 0) height = max(height, ownParams->height);
    height = max(height, getSuggestedMinimumHeight());
    height = resolveSizeAndState(height, heightSpec, 0) & kMeasuredSizeMask;

    if (offsetVerticalAxis) {
      for (View* child : verticalChildren) {
        if (!child || child->getVisibility() == Visibility::Gone) continue;
        LayoutParams& params = paramsOf(*child);
        const Rules& rules = params.getRules(direction);
        const Int childHeight = child->getMeasuredHeight();
        if (rules[kCenterInParent] != 0 || rules[kCenterVertical] != 0) {
          params.top_ = (height - childHeight) / 2;
          params.bottom_ = params.top_ + childHeight;
        } else if (rules[kAlignParentBottom] != 0) {
          params.top_ = height - getPaddingBottom() - childHeight;
          params.bottom_ = params.top_ + childHeight;
        }
      }
    }
  }

  if (horizontalGravity || verticalGravity) {
    const gravity::Rect self{getPaddingLeft(), getPaddingTop(), width - getPaddingRight(),
                             height - getPaddingBottom()};
    const gravity::Rect content =
        gravity::apply(gravity_, right - left, bottom - top, self, direction);
    const Int horizontalOffset = content.left - left;
    const Int verticalOffset = content.top - top;
    for (View* child : verticalChildren) {
      if (!child || child->getVisibility() == Visibility::Gone || child == ignore) continue;
      LayoutParams& params = paramsOf(*child);
      if (horizontalGravity) {
        params.left_ += horizontalOffset;
        params.right_ += horizontalOffset;
      }
      if (verticalGravity) {
        params.top_ += verticalOffset;
        params.bottom_ += verticalOffset;
      }
    }
  }

  if (isLayoutRtl()) {
    const Int offsetWidth = myWidth - width;
    for (View* child : verticalChildren) {
      if (!child || child->getVisibility() == Visibility::Gone) continue;
      LayoutParams& params = paramsOf(*child);
      params.left_ -= offsetWidth;
      params.right_ -= offsetWidth;
    }
  }

  setMeasuredDimension(width, height);
}

void RelativeLayout::measureChildAt(View& child, const LayoutParams& params, Int myWidth,
                                    Int myHeight) {
  child.measure(
      getChildMeasureSpec(params.left_, params.right_, params.width, params.leftMargin,
                          params.rightMargin, getPaddingLeft(), getPaddingRight(), myWidth),
      getChildMeasureSpec(params.top_, params.bottom_, params.height, params.topMargin,
                          params.bottomMargin, getPaddingTop(), getPaddingBottom(), myHeight));
}

void RelativeLayout::measureChildHorizontal(View& child, const LayoutParams& params, Int myWidth,
                                            Int myHeight) {
  const MeasureSpec widthSpec =
      getChildMeasureSpec(params.left_, params.right_, params.width, params.leftMargin,
                          params.rightMargin, getPaddingLeft(), getPaddingRight(), myWidth);
  MeasureSpec heightSpec = MeasureSpec::unspecified();
  if (myHeight < 0) {
    if (params.height >= 0) heightSpec = MeasureSpec::exactly(params.height);
  } else {
    const Int maxHeight = max(0, myHeight - getPaddingTop() - getPaddingBottom() -
                                     params.topMargin - params.bottomMargin);
    heightSpec = params.height == LayoutParams::kMatchParent ? MeasureSpec::exactly(maxHeight)
                                                             : MeasureSpec::atMost(maxHeight);
  }
  child.measure(widthSpec, heightSpec);
}

MeasureSpec RelativeLayout::getChildMeasureSpec(Int childStart, Int childEnd, int32_t childSize,
                                                Int startMargin, Int endMargin, Int startPadding,
                                                Int endPadding, Int mySize) const {
  const bool hasBoth = childStart != kNotSet && childEnd != kNotSet;
  if (mySize < 0) {
    if (hasBoth) return MeasureSpec::exactly(max(0, childEnd - childStart));
    if (childSize >= 0) return MeasureSpec::exactly(childSize);
    return MeasureSpec::unspecified();
  }

  const Int start = childStart != kNotSet ? childStart : startPadding + startMargin;
  const Int end = childEnd != kNotSet ? childEnd : mySize - endPadding - endMargin;
  const Int maxAvailable = end - start;
  if (hasBoth) return MeasureSpec::exactly(max(0, maxAvailable));
  if (childSize >= 0) {
    return MeasureSpec::exactly(maxAvailable >= 0 ? min(maxAvailable, childSize) : Int(childSize));
  }
  if (childSize == LayoutParams::kMatchParent) return MeasureSpec::exactly(max(0, maxAvailable));
  if (childSize == LayoutParams::kWrapContent && maxAvailable >= 0) {
    return MeasureSpec::atMost(maxAvailable);
  }
  return MeasureSpec::unspecified();
}

bool RelativeLayout::positionChildHorizontal(View& child, LayoutParams& params, Int myWidth,
                                             bool wrapContent) {
  const Rules& rules = params.getRules(getLayoutDirection());
  const Int width = child.getMeasuredWidth();
  if (params.left_ == kNotSet && params.right_ != kNotSet) {
    params.left_ = params.right_ - width;
  } else if (params.left_ != kNotSet && params.right_ == kNotSet) {
    params.right_ = params.left_ + width;
  } else if (params.left_ == kNotSet && params.right_ == kNotSet) {
    if (rules[kCenterInParent] != 0 || rules[kCenterHorizontal] != 0) {
      if (wrapContent) {
        positionAtEdge(child, params, myWidth);
      } else {
        params.left_ = (myWidth - width) / 2;
        params.right_ = params.left_ + width;
      }
      return true;
    }
    positionAtEdge(child, params, myWidth);
  }
  return rules[kAlignParentEnd] != 0;
}

void RelativeLayout::positionAtEdge(View& child, LayoutParams& params, Int myWidth) {
  if (isLayoutRtl()) {
    params.right_ = myWidth - getPaddingRight() - params.rightMargin;
    params.left_ = params.right_ - child.getMeasuredWidth();
  } else {
    params.left_ = getPaddingLeft() + params.leftMargin;
    params.right_ = params.left_ + child.getMeasuredWidth();
  }
}

bool RelativeLayout::positionChildVertical(View& child, LayoutParams& params, Int myHeight,
                                           bool wrapContent) {
  const Rules& rules = params.rules_;
  const Int height = child.getMeasuredHeight();
  if (params.top_ == kNotSet && params.bottom_ != kNotSet) {
    params.top_ = params.bottom_ - height;
  } else if (params.top_ != kNotSet && params.bottom_ == kNotSet) {
    params.bottom_ = params.top_ + height;
  } else if (params.top_ == kNotSet && params.bottom_ == kNotSet) {
    const bool center = rules[kCenterInParent] != 0 || rules[kCenterVertical] != 0;
    params.top_ =
        center && !wrapContent ? Int((myHeight - height) / 2) : getPaddingTop() + params.topMargin;
    params.bottom_ = params.top_ + height;
    if (center) return true;
  }
  return rules[kAlignParentBottom] != 0;
}

void RelativeLayout::applyHorizontalSizeRules(LayoutParams& params, Int myWidth,
                                              const Rules& rules) {
  params.left_ = kNotSet;
  params.right_ = kNotSet;
  const Int parentLeft = getPaddingLeft() + params.leftMargin;
  const Int parentRight = myWidth - getPaddingRight() - params.rightMargin;

  if (const LayoutParams* anchor = getRelatedViewParams(rules, kLeftOf)) {
    params.right_ = anchor->left_ - (Int(anchor->leftMargin) + params.rightMargin);
  } else if (params.alignWithParent && rules[kLeftOf] != 0 && myWidth >= 0) {
    params.right_ = parentRight;
  }
  if (const LayoutParams* anchor = getRelatedViewParams(rules, kRightOf)) {
    params.left_ = anchor->right_ + (Int(anchor->rightMargin) + params.leftMargin);
  } else if (params.alignWithParent && rules[kRightOf] != 0) {
    params.left_ = parentLeft;
  }
  if (const LayoutParams* anchor = getRelatedViewParams(rules, kAlignLeft)) {
    params.left_ = anchor->left_ + params.leftMargin;
  } else if (params.alignWithParent && rules[kAlignLeft] != 0) {
    params.left_ = parentLeft;
  }
  if (const LayoutParams* anchor = getRelatedViewParams(rules, kAlignRight)) {
    params.right_ = anchor->right_ - params.rightMargin;
  } else if (params.alignWithParent && rules[kAlignRight] != 0 && myWidth >= 0) {
    params.right_ = parentRight;
  }
  if (rules[kAlignParentLeft] != 0) params.left_ = parentLeft;
  if (rules[kAlignParentRight] != 0 && myWidth >= 0) params.right_ = parentRight;
}

void RelativeLayout::applyVerticalSizeRules(LayoutParams& params, Int myHeight, Int myBaseline) {
  const Rules& rules = params.rules_;
  // A rule for the baseline is the only one that counts.
  const Int baselineOffset = getRelatedViewBaselineOffset(rules);
  if (baselineOffset != -1) {
    params.top_ = myBaseline != -1 ? baselineOffset - myBaseline : baselineOffset;
    params.bottom_ = kNotSet;
    return;
  }

  params.top_ = kNotSet;
  params.bottom_ = kNotSet;
  const Int parentTop = getPaddingTop() + params.topMargin;
  const Int parentBottom = myHeight - getPaddingBottom() - params.bottomMargin;

  if (const LayoutParams* anchor = getRelatedViewParams(rules, kAbove)) {
    params.bottom_ = anchor->top_ - (Int(anchor->topMargin) + params.bottomMargin);
  } else if (params.alignWithParent && rules[kAbove] != 0 && myHeight >= 0) {
    params.bottom_ = parentBottom;
  }
  if (const LayoutParams* anchor = getRelatedViewParams(rules, kBelow)) {
    params.top_ = anchor->bottom_ + (Int(anchor->bottomMargin) + params.topMargin);
  } else if (params.alignWithParent && rules[kBelow] != 0) {
    params.top_ = parentTop;
  }
  if (const LayoutParams* anchor = getRelatedViewParams(rules, kAlignTop)) {
    params.top_ = anchor->top_ + params.topMargin;
  } else if (params.alignWithParent && rules[kAlignTop] != 0) {
    params.top_ = parentTop;
  }
  if (const LayoutParams* anchor = getRelatedViewParams(rules, kAlignBottom)) {
    params.bottom_ = anchor->bottom_ - params.bottomMargin;
  } else if (params.alignWithParent && rules[kAlignBottom] != 0 && myHeight >= 0) {
    params.bottom_ = parentBottom;
  }
  if (rules[kAlignParentTop] != 0) params.top_ = parentTop;
  if (rules[kAlignParentBottom] != 0 && myHeight >= 0) params.bottom_ = parentBottom;
}

// Where the one the rule is about is gone, the one that has the same rule about.
View* RelativeLayout::getRelatedView(const Rules& rules, Rule relation) const {
  if (rules[relation] == 0) return nullptr;
  View* view = findKeyChild(rules[relation]);
  while (view && view->getVisibility() == Visibility::Gone) {
    View* next = findKeyChild(paramsOf(*view).getRules(view->getLayoutDirection())[relation]);
    if (next == view) return nullptr;
    view = next;
  }
  return view;
}

const RelativeLayout::LayoutParams* RelativeLayout::getRelatedViewParams(const Rules& rules,
                                                                         Rule relation) const {
  const View* view = getRelatedView(rules, relation);
  return view ? &paramsOf(*view) : nullptr;
}

Int RelativeLayout::getRelatedViewBaselineOffset(const Rules& rules) const {
  if (View* view = getRelatedView(rules, kAlignBaseline)) {
    // Kept, as the view may go to another kind of parent as it is asked.
    const auto held = view->getLayoutParams();
    const LayoutParams& params = paramsOf(*view);
    const int32_t baseline = view->getBaseline();
    if (baseline != -1) return params.top_ + baseline;
  }
  return -1;
}

void RelativeLayout::onLayout(bool, Int, Int, Int, Int) {
  const PlacedChildren children(*this);
  for (int32_t i = 0; i < children.size(); ++i) {
    if (!children[i] || children[i]->getVisibility() == Visibility::Gone) continue;
    View& child = *children[i];
    const LayoutParams& params = paramsOf(child);
    child.layout(params.left_, params.top_, params.right_, params.bottom_);
  }
}

}  // namespace hydroid::view
