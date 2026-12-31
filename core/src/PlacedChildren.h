#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace hydroid::view {

class View;
class ViewGroup;

// The children that a group is giving their places or measuring, as they were when it began. A
// child may take itself or others out meanwhile. Those are null here from then on, and the others
// stay where they are in this list. One that comes has no size yet, and is not to have its place.
// The group may be measured again in the meantime too, by a platform that does so as it is asked.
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
  std::vector<View*>::const_iterator begin() const { return children_.begin(); }
  std::vector<View*>::const_iterator end() const { return children_.end(); }

  // Not while going through them.
  void add(View& child) { children_.push_back(&child); }

  // The child is not in the group any more, and may be on its way to be destroyed.
  static void forget(const ViewGroup& group, const View& child);

 private:
  const ViewGroup& group_;
  std::vector<View*> children_;
  PlacedChildren* const outer_;
};

}  // namespace hydroid::view
