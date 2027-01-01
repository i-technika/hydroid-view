// Copyright (C) 2011 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, GridLayout of AOSP's android17-qpr2-release.

#include "hydroid/view/GridLayout.h"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <stdexcept>

#include "LayoutRequests.h"
#include "PlacedChildren.h"
#include "hydroid/view/Gravity.h"
#include "hydroid/view/Space.h"

namespace hydroid::view {

namespace {

using Alignment = GridLayout::Alignment;

constexpr Int kZero = 0;

// As Math.round.
Int round(float value) {
  return Int::fromFloat(static_cast<float>(std::floor(double{value} + 0.5)));
}

bool isGone(const View& view) { return view.getVisibility() == Visibility::Gone; }

// Where `key` is in `keys`, at the end of which it is put if it is not there.
template <class T>
size_t indexOf(std::vector<T>& keys, const T& key) {
  const auto found = std::find(keys.begin(), keys.end(), key);
  const auto index = static_cast<size_t>(found - keys.begin());
  if (found == keys.end()) keys.push_back(key);
  return index;
}

// As MeasureSpec.adjust was before Android M, which GridLayout still has: a size that would be
// below 0 is a very large one.
MeasureSpec without(MeasureSpec spec, Int padding) {
  return {MeasureSpec::fromBits(spec.bits() - padding).size(), spec.mode()};
}

Alignment alignmentOf(int32_t gravity, bool horizontal) {
  // This leaves out what START and END have more than LEFT and RIGHT, so in Android too they are
  // the left and the right of a layout in either direction.
  const int32_t bits = horizontal ? gravity & gravity::kHorizontalMask
                                  : (gravity & gravity::kVerticalMask) >> gravity::kAxisYShift;
  switch (bits) {
    case gravity::kLeft: return horizontal ? Alignment::Left : Alignment::Leading;
    case gravity::kRight: return horizontal ? Alignment::Right : Alignment::Trailing;
    case gravity::kFillHorizontal: return Alignment::Fill;
    case gravity::kCenterHorizontal: return Alignment::Center;
    default: return Alignment::Undefined;
  }
}

}  // namespace

// ---- Spec and LayoutParams

GridLayout::Spec::Spec(int32_t start, int32_t size, Alignment alignment, float weight)
    : startDefined_(start != kUndefined),
      span_{start, Int(start) + size},
      alignment_(alignment),
      weight_(weight) {
  if (startDefined_ && start < 0) throw std::invalid_argument("The index of a cell is below 0");
  if (size < 0) throw std::invalid_argument("The number of cells is below 0");
  if (span_.max < start) throw std::invalid_argument("The index of a cell is too large");
}

Alignment GridLayout::Spec::getAbsoluteAlignment(bool horizontal) const {
  if (alignment_ != Alignment::Undefined) return alignment_;
  if (weight_ != 0) return Alignment::Fill;
  return horizontal ? Alignment::Leading : Alignment::Baseline;
}

GridLayout::LayoutParams::LayoutParams(const Spec& rowSpec, const Spec& columnSpec)
    : LayoutParams(kWrapContent, kWrapContent) {
  row = rowSpec;
  column = columnSpec;
}

GridLayout::LayoutParams::LayoutParams(int32_t w, int32_t h) : MarginLayoutParams(w, h) {
  // The class of the margins has a private constant of this name.
  constexpr int32_t kUnset = GridLayout::kUndefined;
  setMargins(kUnset, kUnset, kUnset, kUnset);
}

GridLayout::LayoutParams::LayoutParams(const view::LayoutParams& source)
    : MarginLayoutParams(source) {
  if (const auto* same = dynamic_cast<const LayoutParams*>(&source)) {
    row = same->row;
    column = same->column;
  }
}

void GridLayout::LayoutParams::setGravity(int32_t gravity) {
  row.alignment_ = alignmentOf(gravity, false);
  column.alignment_ = alignmentOf(gravity, true);
}

GridLayout::LayoutParams& GridLayout::paramsOf(const View& child) {
  return static_cast<LayoutParams&>(*child.getLayoutParams());
}

const GridLayout::Spec& GridLayout::specOf(const View& child, bool horizontal) {
  const LayoutParams& params = paramsOf(child);
  return horizontal ? params.column : params.row;
}

std::shared_ptr<view::LayoutParams> GridLayout::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>();
}

std::shared_ptr<view::LayoutParams> GridLayout::generateLayoutParams(
    const std::shared_ptr<view::LayoutParams>& source) {
  return std::make_shared<LayoutParams>(*source);
}

bool GridLayout::checkLayoutParams(const view::LayoutParams& params) const {
  const auto* grid = dynamic_cast<const LayoutParams*>(&params);
  if (!grid) return false;
  checkSpec(grid->column, true);
  checkSpec(grid->row, false);
  return true;
}

void GridLayout::checkSpec(const Spec& spec, bool horizontal) const {
  const int32_t count = (horizontal ? horizontal_ : vertical_).definedCount;
  if (count == kUndefined) return;
  if (spec.span_.max > count || spec.span_.size() > count) {
    throw std::invalid_argument("The layout params have cells the GridLayout does not have");
  }
}

// ---- Alignment

// How much of `size`, which has the margins in it, is before the line the child is aligned to.
Int GridLayout::alignmentValue(Alignment alignment, const View& child, Int size) const {
  switch (alignment) {
    case Alignment::Leading: return 0;
    case Alignment::Trailing: return size;
    case Alignment::Left: return child.isLayoutRtl() ? size : Int(0);
    case Alignment::Right: return child.isLayoutRtl() ? Int(0) : size;
    case Alignment::Center: return size >> 1;
    case Alignment::Baseline: {
      if (isGone(child)) return 0;
      const auto baseline = baselines_.find(&child);
      return baseline == baselines_.end() ? Int(kUndefined) : baseline->second;
    }
    case Alignment::Fill:
    case Alignment::Undefined: break;
  }
  return kUndefined;
}

// How far a group of children is from the start of its cells, which have `space` more than it
// needs.
Int GridLayout::gravityOffset(Alignment alignment, const View& child, Int space) {
  switch (alignment) {
    case Alignment::Trailing: return space;
    case Alignment::Left: return child.isLayoutRtl() ? space : Int(0);
    case Alignment::Right: return child.isLayoutRtl() ? Int(0) : space;
    case Alignment::Center: return space >> 1;
    case Alignment::Undefined: return kUndefined;
    case Alignment::Leading:
    case Alignment::Baseline:
    case Alignment::Fill: break;
  }
  return 0;
}

void GridLayout::Bounds::reset() {
  before = after = total = kUndefined;
  stretches = true;
}

void GridLayout::Bounds::include(Int newBefore, Int newAfter) {
  before = max(before, newBefore);
  after = max(after, newAfter);
  total = max(total, newBefore + newAfter);
}

Int GridLayout::Bounds::size(bool least) const {
  const Int size = !least && stretches ? Int(kMaxSize) : before + after;
  return isBaseline ? max(size, total) : size;
}

Int GridLayout::Bounds::getOffset(Int alignmentValue) const {
  const Int offset = before - alignmentValue;
  return isBaseline ? max(0, offset) : offset;
}

// ---- Axis

int32_t GridLayout::Axis::getMaxIndex() {
  if (!maxIndex_) {
    Int result = 0;
    for (int32_t i = 0; i < grid.getChildCount(); ++i) {
      const Interval& span = specOf(*grid.getChildAt(i), horizontal).span_;
      result = max(result, max(max(span.min, span.max), span.size()));
    }
    maxIndex_ = result;
  }
  return *maxIndex_;
}

int32_t GridLayout::Axis::getCount() { return std::max(definedCount, getMaxIndex()); }

void GridLayout::Axis::setCount(int32_t count) {
  if (count != kUndefined && count < getMaxIndex()) {
    throw std::invalid_argument("A child of the GridLayout is in a cell above the count");
  }
  definedCount = count;
}

void GridLayout::Axis::invalidateStructure() {
  maxIndex_.reset();
  // The arcs point to the values of the links.
  arcs_.reset();
  groups_.reset();
  for (auto& links : links_) links.reset();
  for (auto& margins : margins_) margins.reset();
  locations_.reset();
  hasWeights_.reset();
  deltas_.clear();
  invalidateValues();
}

void GridLayout::Axis::invalidateValues() {
  groupsValid_ = false;
  for (bool& valid : linksValid_) valid = false;
  for (bool& valid : marginsValid_) valid = false;
  locationsValid_ = false;
}

GridLayout::Groups& GridLayout::Axis::getGroups() {
  if (!groups_) {
    groups_.emplace();
    std::vector<Spec> keys;
    for (int32_t i = 0; i < grid.getChildCount(); ++i) {
      const Spec& spec = specOf(*grid.getChildAt(i), horizontal);
      const size_t index = indexOf(keys, spec);
      groups_->index.push_back(index);
      groups_->bounds.resize(keys.size());
      groups_->bounds[index].isBaseline =
          spec.getAbsoluteAlignment(horizontal) == Alignment::Baseline;
    }
    for (const Spec& key : keys) groups_->spans.push_back(key.span_);
  }
  if (!groupsValid_) {
    computeBounds();
    groupsValid_ = true;
  }
  return *groups_;
}

void GridLayout::Axis::computeBounds() {
  for (Bounds& bounds : groups_->bounds) bounds.reset();
  deltas_.resize(groups_->index.size());
  for (size_t i = 0; i < groups_->index.size(); ++i) {
    const View& child = *grid.getChildAt(static_cast<int32_t>(i));
    const Spec& spec = specOf(child, horizontal);
    const Int size =
        grid.getSizeWithMargins(child, horizontal) + (spec.weight_ == 0 ? Int(0) : deltas_[i]);
    Bounds& bounds = groups_->bounds[groups_->index[i]];
    bounds.stretches = bounds.stretches && spec.canStretch();
    const Int before = grid.alignmentValue(spec.getAbsoluteAlignment(horizontal), child, size);
    bounds.include(before, size - before);
  }
}

// Of each span, how large the largest group with it is at least, or how small the smallest one has
// to be at most, as a value below 0 on the span from its end to its start.
GridLayout::Links& GridLayout::Axis::getLinks(bool forward) {
  const Groups& groups = getGroups();
  std::optional<Links>& links = links_[forward];
  if (!links) {
    links.emplace();
    for (const Interval& span : groups.spans) {
      links->index.push_back(indexOf(links->spans, forward ? span : span.inverse()));
    }
    links->values.resize(links->spans.size());
  }
  if (!linksValid_[forward]) {
    std::fill(links->values.begin(), links->values.end(), Int(kUndefined));
    for (size_t i = 0; i < groups.bounds.size(); ++i) {
      const Int size = groups.bounds[i].size(forward);
      Int& value = links->values[links->index[i]];
      value = max(value, forward ? size : -size);
    }
    linksValid_[forward] = true;
  }
  return *links;
}

std::vector<GridLayout::Arc>& GridLayout::Axis::getArcs() {
  if (!arcs_) createArcs();
  // The arcs have the values of these.
  getLinks(true);
  getLinks(false);
  return *arcs_;
}

void GridLayout::Axis::createArcs() {
  const int32_t count = getCount();
  std::vector<Arc> least;
  std::vector<Arc> most;
  std::vector<bool> hasCell(static_cast<size_t>(count));
  for (const bool forward : {true, false}) {
    const Links& links = getLinks(forward);
    for (size_t i = 0; i < links.spans.size(); ++i) {
      const Interval& span = links.spans[i];
      if (std::min<int32_t>(span.min, span.max) < 0 ||
          std::max<int32_t>(span.min, span.max) > count) {
        throw std::logic_error("The layout params of a GridLayout have changed during its layout");
      }
      if (span.size() == 0) continue;
      (forward ? least : most).push_back({span, &links.values[i]});
      if (span.size() == 1) hasCell[static_cast<size_t>(int32_t{span.min})] = true;
    }
  }

  if (orderPreserved) {
    for (int32_t i = 0; i < count; ++i) {
      if (!hasCell[static_cast<size_t>(i)]) least.push_back({{i, i + 1}, &kZero});
    }
  }
  if (count > 0) {
    least.push_back({{0, count}, &parentMin_});
    most.push_back({{count, 0}, &parentMax_});
  }

  arcs_ = sortArcs(least);
  const std::vector<Arc> sortedMost = sortArcs(most);
  arcs_->insert(arcs_->end(), sortedMost.begin(), sortedMost.end());
}

// Each arc before those that start where it ends, with which one pass of `solve` is enough.
std::vector<GridLayout::Arc> GridLayout::Axis::sortArcs(const std::vector<Arc>& arcs) {
  const auto at = [](Int location) { return static_cast<size_t>(int32_t{location}); };
  std::vector<std::vector<const Arc*>> arcsFrom(at(getCount()) + 1);
  for (const Arc& arc : arcs) arcsFrom[at(arc.span.min)].push_back(&arc);

  // Backwards, each arc after everything that can be reached from its end. Not recursive, as in
  // Android, since a path is as long as the grid.
  struct Step {
    size_t location;
    size_t next = 0;
  };
  std::vector<Arc> reversed;
  reversed.reserve(arcs.size());
  std::vector<bool> visited(arcsFrom.size());
  for (size_t start = 0; start < arcsFrom.size(); ++start) {
    if (visited[start]) continue;
    visited[start] = true;
    std::vector<Step> path;
    path.push_back({start});
    while (!path.empty()) {
      Step& step = path.back();
      const std::vector<const Arc*>& from = arcsFrom[step.location];
      if (step.next > 0) reversed.push_back(*from[step.next - 1]);
      if (step.next == from.size()) {
        path.pop_back();
        continue;
      }
      // Its arc is added once this one is back on top.
      const size_t end = at(from[step.next++]->span.max);
      if (!visited[end]) {
        visited[end] = true;
        path.push_back({end});
      }
    }
  }
  std::reverse(reversed.begin(), reversed.end());
  return reversed;
}

// The least locations that all arcs allow, with the algorithm of Bellman and Ford. Where there are
// none it gives up, or drops arcs that limit how large something can be until there are.
bool GridLayout::Axis::solve(std::vector<Int>& locations, bool dropsArcs) {
  std::vector<Arc>& arcs = getArcs();
  const auto relax = [&locations](const Arc& arc) {
    if (!arc.valid) return false;
    const Int candidate = locations[static_cast<size_t>(int32_t{arc.span.min})] + *arc.value;
    Int& location = locations[static_cast<size_t>(int32_t{arc.span.max})];
    if (candidate <= location) return false;
    location = candidate;
    return true;
  };

  for (size_t attempt = 0; attempt < arcs.size(); ++attempt) {
    std::fill(locations.begin(), locations.end(), Int(0));
    for (size_t i = 0; i < locations.size(); ++i) {
      bool changed = false;
      for (const Arc& arc : arcs) changed = relax(arc) || changed;
      if (!changed) return true;
    }
    if (!dropsArcs) return false;

    // Those that still change something are in the cycles that have no answer.
    std::vector<bool> culprits(arcs.size());
    for (size_t i = 0; i < locations.size(); ++i) {
      for (size_t j = 0; j < arcs.size(); ++j) {
        if (relax(arcs[j])) culprits[j] = true;
      }
    }
    for (size_t i = 0; i < arcs.size(); ++i) {
      if (!culprits[i] || arcs[i].span.min < arcs[i].span.max) continue;
      arcs[i].valid = false;
      break;
    }
  }
  return true;
}

const std::vector<Int>& GridLayout::Axis::getMargins(bool leading) {
  std::optional<std::vector<Int>>& margins = margins_[leading];
  if (!margins) margins.emplace(static_cast<size_t>(getCount()) + 1);
  if (!marginsValid_[leading]) {
    for (int32_t i = 0; i < grid.getChildCount(); ++i) {
      const View& child = *grid.getChildAt(i);
      if (isGone(child)) continue;
      const Interval& span = specOf(child, horizontal).span_;
      Int& margin = margins->at(static_cast<size_t>(int32_t{leading ? span.min : span.max}));
      margin = max(margin, grid.getOwnMargin(child, horizontal, leading));
    }
    marginsValid_[leading] = true;
  }
  return *margins;
}

bool GridLayout::Axis::hasWeights() {
  if (!hasWeights_) {
    hasWeights_ = false;
    for (int32_t i = 0; i < grid.getChildCount(); ++i) {
      const View& child = *grid.getChildAt(i);
      if (!isGone(child) && specOf(child, horizontal).weight_ != 0) hasWeights_ = true;
    }
  }
  return *hasWeights_;
}

float GridLayout::Axis::getTotalWeight() {
  float total = 0;
  for (int32_t i = 0; i < grid.getChildCount(); ++i) {
    const View& child = *grid.getChildAt(i);
    if (!isGone(child)) total += specOf(child, horizontal).weight_;
  }
  return total;
}

void GridLayout::Axis::shareOutDelta(Int delta, float totalWeight) {
  deltas_.assign(static_cast<size_t>(grid.getChildCount()), 0);
  for (size_t i = 0; i < deltas_.size(); ++i) {
    const View& child = *grid.getChildAt(static_cast<int32_t>(i));
    const float weight = specOf(child, horizontal).weight_;
    if (isGone(child) || weight == 0) continue;
    deltas_[i] = round(weight * static_cast<float>(int32_t{delta}) / totalWeight);
    delta -= deltas_[i];
    totalWeight -= weight;
  }
}

// Finds the most that can be shared out by the weights with everything still in the grid.
void GridLayout::Axis::solveAndDistributeSpace(std::vector<Int>& locations) {
  deltas_.assign(static_cast<size_t>(grid.getChildCount()), 0);
  solve(locations);
  Int tooMuch = parentMin_ * grid.getChildCount() + 1;
  if (tooMuch < 2) return;

  const float totalWeight = getTotalWeight();
  Int least = 0;
  Int best = -1;
  bool solved = true;
  while (least < tooMuch) {
    const Int delta = static_cast<int32_t>((int64_t{least} + int64_t{tooMuch}) / 2);
    invalidateValues();
    shareOutDelta(delta, totalWeight);
    solved = solve(locations, false);
    if (solved) {
      best = delta;
      least = delta + 1;
    } else {
      tooMuch = delta;
    }
  }
  if (best > 0 && !solved) {
    invalidateValues();
    shareOutDelta(best, totalWeight);
    solve(locations);
  }
}

const std::vector<Int>& GridLayout::Axis::getLocations() {
  if (!locations_) locations_.emplace(static_cast<size_t>(getCount()) + 1);
  if (!locationsValid_) {
    std::vector<Int>& locations = *locations_;
    if (hasWeights()) {
      solveAndDistributeSpace(locations);
    } else {
      solve(locations);
    }
    // Where the lines may be in any order the first need not be the one at 0.
    if (!orderPreserved) {
      const Int first = locations[0];
      for (Int& location : locations) location -= first;
    }
    locationsValid_ = true;
  }
  return *locations_;
}

Int GridLayout::Axis::measure(Int least, Int most) {
  parentMin_ = least;
  parentMax_ = -most;
  locationsValid_ = false;
  return getLocations().back();
}

Int GridLayout::Axis::getMeasure(MeasureSpec spec) {
  switch (spec.mode()) {
    case MeasureSpec::Mode::Exactly: return measure(spec.size(), spec.size());
    case MeasureSpec::Mode::AtMost: return measure(0, spec.size());
    case MeasureSpec::Mode::Unspecified: break;
  }
  return measure(0, kMaxSize);
}

void GridLayout::Axis::layout(Int size) { measure(size, size); }

// ---- GridLayout

void GridLayout::setOrientation(Orientation orientation) {
  if (orientation == orientation_) return;
  orientation_ = orientation;
  invalidateStructure();
  requestLayout();
}

void GridLayout::setCount(Axis& axis, int32_t count) {
  axis.setCount(count);
  invalidateStructure();
  requestLayout();
}

void GridLayout::setOrderPreserved(Axis& axis, bool preserved) {
  axis.orderPreserved = preserved;
  invalidateStructure();
  requestLayout();
}

void GridLayout::setUseDefaultMargins(bool use) {
  useDefaultMargins_ = use;
  requestLayout();
}

void GridLayout::setDefaultGap(int32_t gap) {
  if (gap == defaultGap_) return;
  defaultGap_ = gap;
  // The margins of the cells only grow until then.
  invalidateStructure();
  requestLayout();
}

void GridLayout::setAlignmentMode(AlignmentMode mode) {
  alignmentMode_ = mode;
  requestLayout();
}

void GridLayout::invalidateStructure() {
  placedSpecs_.reset();
  horizontal_.invalidateStructure();
  vertical_.invalidateStructure();
}

void GridLayout::invalidateValues() {
  horizontal_.invalidateValues();
  vertical_.invalidateValues();
}

void GridLayout::requestLayout() {
  // Before the platform hears of it, as that may measure at once and only lay out later.
  invalidateValues();
  ViewGroup::requestLayout();
}

void GridLayout::onViewAdded(View&) { invalidateStructure(); }

void GridLayout::onViewRemoved(View&) { invalidateStructure(); }

void GridLayout::onSetLayoutParams(View&) { invalidateStructure(); }

void GridLayout::onChildGoneChanged(View&) { invalidateStructure(); }

Int GridLayout::getOwnMargin(const View& child, bool horizontal, bool leading) const {
  const LayoutParams& params = paramsOf(child);
  const Int margin = horizontal ? (leading ? params.leftMargin : params.rightMargin)
                                : (leading ? params.topMargin : params.bottomMargin);
  if (margin != kUndefined) return margin;
  return useDefaultMargins_ && !dynamic_cast<const Space*>(&child) ? Int(defaultGap_ / 2) : Int(0);
}

Int GridLayout::getMargin(const View& child, bool horizontal, bool leading) {
  if (alignmentMode_ == AlignmentMode::Margins) return getOwnMargin(child, horizontal, leading);
  const Interval& span = specOf(child, horizontal).span_;
  return axisOf(horizontal)
      .getMargins(leading)
      .at(static_cast<size_t>(int32_t{leading ? span.min : span.max}));
}

Int GridLayout::getTotalMargin(const View& child, bool horizontal) {
  return getMargin(child, horizontal, true) + getMargin(child, horizontal, false);
}

Int GridLayout::getSizeWithMargins(const View& child, bool horizontal) {
  if (isGone(child)) return 0;
  return (horizontal ? child.getMeasuredWidth() : child.getMeasuredHeight()) +
         getTotalMargin(child, horizontal);
}

// Gives the children with no row or column of their own the next cells that are free. The major
// direction is the one with more and more cells, as the rows of a horizontal grid.
void GridLayout::placeChildren() {
  const bool horizontal = orientation_ == Orientation::Horizontal;
  const int32_t defined = axisOf(horizontal).definedCount;
  const Int count = defined == kUndefined ? 0 : defined;
  Int major, minor;
  // The first free cell of each column of a horizontal grid.
  std::vector<Int> ends(static_cast<size_t>(int32_t{count}));

  for (int32_t i = 0; i < getChildCount(); ++i) {
    LayoutParams& params = paramsOf(*getChildAt(i));
    Spec& majorSpec = horizontal ? params.row : params.column;
    Spec& minorSpec = horizontal ? params.column : params.row;

    const Int majorSize = majorSpec.span_.size();
    if (majorSpec.startDefined_) major = majorSpec.span_.min;

    Int minorSize = minorSpec.span_.size();
    if (minorSpec.startDefined_) minor = minorSpec.span_.min;
    if (count != 0) {
      if (minorSpec.startDefined_ && minor > count) {
        throw std::invalid_argument("The layout params have cells the GridLayout does not have");
      }
      minorSize = min(minorSize, minorSpec.startDefined_ ? count - minor : count);

      const auto isFree = [&] {
        if (minor + minorSize > count) return false;
        const auto begin = ends.begin() + minor;
        return std::all_of(begin, begin + minorSize, [&](Int end) { return end <= major; });
      };
      if (!majorSpec.startDefined_ || !minorSpec.startDefined_) {
        while (!isFree()) {
          if (minorSpec.startDefined_) {
            major += 1;
          } else if (minor + minorSize <= count) {
            minor += 1;
          } else {
            minor = 0;
            major += 1;
          }
        }
      }
      const Int end = min(minor + minorSize, count);
      std::fill(ends.begin() + min(minor, count), ends.begin() + end, major + majorSize);
    }

    majorSpec.span_ = {major, major + majorSize};
    minorSpec.span_ = {minor, minor + minorSize};
    minor += minorSize;
  }
}

std::vector<GridLayout::Spec> GridLayout::getSpecs() const {
  std::vector<Spec> specs;
  specs.reserve(static_cast<size_t>(getChildCount()) * 2);
  for (int32_t i = 0; i < getChildCount(); ++i) {
    const LayoutParams& params = paramsOf(*getChildAt(i));
    specs.push_back(params.row);
    specs.push_back(params.column);
  }
  return specs;
}

void GridLayout::placeChildrenIfNeeded() {
  if (placedSpecs_ && *placedSpecs_ == getSpecs()) return;
  placeChildren();
  // Someone may have asked for a count since the last change.
  invalidateStructure();
  placedSpecs_ = getSpecs();
}

// Before anything is found out that depends on them, as a child may change the others as it is
// asked for its own.
void GridLayout::findBaselines() {
  baselines_.clear();
  for (int32_t i = 0; i < getChildCount(); ++i) {
    View& child = *getChildAt(i);
    if (isGone(child) ||
        (specOf(child, true).getAbsoluteAlignment(true) != Alignment::Baseline &&
         specOf(child, false).getAbsoluteAlignment(false) != Alignment::Baseline)) {
      continue;
    }
    const int32_t baseline = child.getBaseline();
    if (baseline != -1) baselines_[&child] = baseline;
  }
  if (!placedSpecs_) placeChildrenIfNeeded();
}

void GridLayout::measureInCells(View& child, MeasureSpec widthSpec, MeasureSpec heightSpec,
                                Int width, Int height) {
  child.measure(getChildMeasureSpec(widthSpec, getTotalMargin(child, true), width),
                getChildMeasureSpec(heightSpec, getTotalMargin(child, false), height));
}

void GridLayout::measureCells(MeasureSpec widthSpec, MeasureSpec heightSpec, bool firstPass) {
  const bool horizontal = orientation_ == Orientation::Horizontal;
  for (int32_t i = 0; i < getChildCount(); ++i) {
    // Those with no cells yet, if one before this has added a child or has changed its params.
    if (!placedSpecs_) placeChildrenIfNeeded();
    View& child = *getChildAt(i);
    if (isGone(child)) continue;
    const LayoutParams& params = paramsOf(child);
    if (firstPass) {
      measureInCells(child, widthSpec, heightSpec, params.width, params.height);
      continue;
    }

    // One that fills its cells is as large as they have come to be.
    const Spec& spec = specOf(child, horizontal);
    if (spec.getAbsoluteAlignment(horizontal) != Alignment::Fill) continue;
    const std::vector<Int>& locations = axisOf(horizontal).getLocations();
    const Int cells = locations.at(static_cast<size_t>(int32_t{spec.span_.max})) -
                      locations.at(static_cast<size_t>(int32_t{spec.span_.min}));
    const Int size = cells - getTotalMargin(child, horizontal);
    measureInCells(child, widthSpec, heightSpec, horizontal ? size : Int(params.width),
                   horizontal ? Int(params.height) : size);
  }
  if (!placedSpecs_) placeChildrenIfNeeded();
}

void GridLayout::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  placeChildrenIfNeeded();
  invalidateValues();

  const Int horizontalPadding = getPaddingLeft() + getPaddingRight();
  const Int verticalPadding = getPaddingTop() + getPaddingBottom();
  const MeasureSpec innerWidth = without(widthSpec, horizontalPadding);
  const MeasureSpec innerHeight = without(heightSpec, verticalPadding);
  measureCells(innerWidth, innerHeight, true);

  // The size across is known after the children have the one along the orientation.
  Int width, height;
  findBaselines();
  if (orientation_ == Orientation::Horizontal) {
    width = horizontal_.getMeasure(innerWidth);
    measureCells(innerWidth, innerHeight, false);
    findBaselines();
    height = vertical_.getMeasure(innerHeight);
  } else {
    height = vertical_.getMeasure(innerHeight);
    measureCells(innerWidth, innerHeight, false);
    findBaselines();
    width = horizontal_.getMeasure(innerWidth);
  }

  setMeasuredDimension(
      resolveSizeAndState(max(width + horizontalPadding, getSuggestedMinimumWidth()), widthSpec, 0),
      resolveSizeAndState(max(height + verticalPadding, getSuggestedMinimumHeight()), heightSpec,
                          0));
}

void GridLayout::onLayout(bool, Int left, Int top, Int right, Int bottom) {
  const Int targetWidth = right - left;
  // Copies, as a child that requests a layout during this one has them found out again.
  std::vector<Int> columns;
  std::vector<Int> rows;
  const auto place = [&] {
    placeChildrenIfNeeded();
    findBaselines();
    horizontal_.layout(targetWidth - getPaddingLeft() - getPaddingRight());
    vertical_.layout(bottom - top - getPaddingTop() - getPaddingBottom());
    columns = horizontal_.getLocations();
    rows = vertical_.getLocations();
  };
  uint32_t layout = ++layouts_;
  place();
  const auto at = [](const std::vector<Int>& locations, Int index) {
    return locations.at(static_cast<size_t>(int32_t{index}));
  };

  const PlacedChildren children(*this);
  for (int32_t i = 0; i < children.size(); ++i) {
    // As in measureCells.
    if (!placedSpecs_ || layout != layouts_) {
      layout = layouts_;
      place();
    }
    // That may have taken this one out, too.
    if (!children[i] || isGone(*children[i])) continue;
    View& child = *children[i];
    // Others may have left or come before it.
    const auto index = static_cast<size_t>(getChildAt(i) == &child ? i : indexOfChild(&child));
    const Spec& column = specOf(child, true);
    const Spec& row = specOf(child, false);

    const Int x = at(columns, column.span_.min);
    const Int y = at(rows, row.span_.min);
    const Int cellWidth = at(columns, column.span_.max) - x;
    const Int cellHeight = at(rows, row.span_.max) - y;
    const Int childWidth = child.getMeasuredWidth();
    const Int childHeight = child.getMeasuredHeight();
    const Alignment alignX = column.getAbsoluteAlignment(true);
    const Alignment alignY = row.getAbsoluteAlignment(false);

    const Int leftMargin = getMargin(child, true, true);
    const Int topMargin = getMargin(child, false, true);
    const Int rightMargin = getMargin(child, true, false);
    const Int marginsX = leftMargin + rightMargin;
    const Int marginsY = topMargin + getMargin(child, false, false);

    // Where the group is in its cells, and the child in the group.
    const auto offsetOf = [&](Axis& of, Alignment alignment, Int cells, Int size) {
      const Groups& groups = of.getGroups();
      const Bounds& bounds = groups.bounds[groups.index[index]];
      return gravityOffset(alignment, child, cells - bounds.size(true)) +
             bounds.getOffset(alignmentValue(alignment, child, size));
    };
    const Int dx = x + offsetOf(horizontal_, alignX, cellWidth, childWidth + marginsX);
    const Int dy = y + offsetOf(vertical_, alignY, cellHeight, childHeight + marginsY);

    const Int width = alignX == Alignment::Fill ? cellWidth - marginsX : childWidth;
    const Int height = alignY == Alignment::Fill ? cellHeight - marginsY : childHeight;
    const Int childLeft = isLayoutRtl() ? targetWidth - width - getPaddingRight() - rightMargin - dx
                                        : getPaddingLeft() + leftMargin + dx;
    const Int childTop = getPaddingTop() + dy + topMargin;
    if (width != childWidth || height != childHeight) {
      const LayoutRequests::MeasuringLate late(child);
      child.measure(MeasureSpec::exactly(width), MeasureSpec::exactly(height));
    }
    child.layout(childLeft, childTop, childLeft + width, childTop + height);
  }
}

}  // namespace hydroid::view
