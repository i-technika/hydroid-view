#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace hydroid::view {

class View;
class ViewGroup;

// The children that a group is giving their places, as they were when it began. A child may take
// itself or others out in its layout(). Those are null here from then on, and the others stay where
// they are in this list. One that comes meanwhile has no size yet, and is not to have its place.
class PlacedChildren {
 public:
  explicit PlacedChildren(const ViewGroup& group);
  // For a group that has them in an order of its own, with null where it has none.
  PlacedChildren(const ViewGroup& group, std::vector<View*> children);
  ~PlacedChildren();
  PlacedChildren(const PlacedChildren&) = delete;
  PlacedChildren& operator=(const PlacedChildren&) = delete;

  int32_t size() const { return static_cast<int32_t>(children_.size()); }
  View* operator[](int32_t index) const { return children_[static_cast<size_t>(index)]; }

  // The child is not in the group any more, and may be on its way to be destroyed.
  static void forget(const ViewGroup& group, const View& child);

 private:
  const ViewGroup& group_;
  std::vector<View*> children_;
  PlacedChildren* const outer_;
};

}  // namespace hydroid::view
