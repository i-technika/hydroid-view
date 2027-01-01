#include "PlacedChildren.h"

#include <algorithm>
#include <utility>

#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

namespace {

thread_local PlacedChildren* current = nullptr;

std::vector<View*> childrenOf(const ViewGroup& group) {
  std::vector<View*> children;
  children.reserve(static_cast<size_t>(group.getChildCount()));
  for (int32_t i = 0; i < group.getChildCount(); ++i) children.push_back(group.getChildAt(i));
  return children;
}

}  // namespace

PlacedChildren::PlacedChildren(const ViewGroup& group) : PlacedChildren(group, childrenOf(group)) {}

PlacedChildren::PlacedChildren(const ViewGroup& group, std::vector<View*> children)
    : group_(group), children_(std::move(children)), outer_(current) {
  current = this;
}

PlacedChildren::~PlacedChildren() { current = outer_; }

void PlacedChildren::forget(const ViewGroup& group, const View& child) {
  for (PlacedChildren* placed = current; placed; placed = placed->outer_) {
    if (&placed->group_ != &group) continue;
    std::replace(placed->children_.begin(), placed->children_.end(), const_cast<View*>(&child),
                 static_cast<View*>(nullptr));
  }
}

}  // namespace hydroid::view
