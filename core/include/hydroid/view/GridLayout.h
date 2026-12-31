// Copyright (C) 2011 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, GridLayout of AOSP's android17-qpr2-release.

#pragma once

#include <limits>
#include <optional>
#include <unordered_map>
#include <vector>

#include "hydroid/view/ViewGroup.h"

namespace hydroid::view {

// As android.widget.GridLayout: children in the cells of a grid, which may take more than one.
class GridLayout : public ViewGroup {
 public:
  enum class Orientation : int32_t { Horizontal = 0, Vertical = 1 };
  enum class AlignmentMode : int32_t { Bounds = 0, Margins = 1 };

  // For a count, an index or a margin that the layout is to find by itself.
  static constexpr int32_t kUndefined = std::numeric_limits<int32_t>::min();

  // Where a child goes in its cells, in one direction. Leading is the top, or the start of a layout
  // in either direction, and Trailing the bottom or the end.
  enum class Alignment : int32_t {
    Undefined = 0,
    Leading = 1,
    Trailing = 2,
    Left = 3,
    Right = 4,
    Center = 5,
    Baseline = 6,
    Fill = 7,
  };

  // Lines of the grid, which `size` cells are between.
  struct Interval {
    Int min, max;

    Int size() const { return max - min; }
    Interval inverse() const { return {max, min}; }
    bool operator==(const Interval& other) const { return min == other.min && max == other.max; }
  };

  // The rows or the columns of a child. A start that is kUndefined is after the child before.
  class Spec {
   public:
    // Throws where the cells are not ones a grid can have.
    explicit Spec(int32_t start = kUndefined, int32_t size = 1,
                  Alignment alignment = Alignment::Undefined, float weight = 0);

    bool isStartDefined() const { return startDefined_; }
    const Interval& getSpan() const { return span_; }
    Alignment getAlignment() const { return alignment_; }
    float getWeight() const { return weight_; }

    // Whatever the weights are, as in Android.
    bool operator==(const Spec& other) const {
      return alignment_ == other.alignment_ && span_ == other.span_;
    }

   private:
    friend class GridLayout;

    Alignment getAbsoluteAlignment(bool horizontal) const;
    // Whether the cells can be larger than the child wants them to be.
    bool canStretch() const { return alignment_ != Alignment::Undefined || weight_ != 0; }

    bool startDefined_;
    Interval span_;
    Alignment alignment_;
    float weight_;
  };

  class LayoutParams : public MarginLayoutParams {
   public:
    // With margins that are kUndefined, for which see setUseDefaultMargins.
    explicit LayoutParams(const Spec& rowSpec = Spec(), const Spec& columnSpec = Spec());
    LayoutParams(int32_t w, int32_t h);
    explicit LayoutParams(const view::LayoutParams& source);

    // The alignments of both specs, by the bits of Gravity.
    void setGravity(int32_t gravity);

    Spec row;
    Spec column;
  };

  void setOrientation(Orientation orientation);
  Orientation getOrientation() const { return orientation_; }
  void setRowCount(int32_t count) { setCount(vertical_, count); }
  int32_t getRowCount() { return vertical_.getCount(); }
  void setColumnCount(int32_t count) { setCount(horizontal_, count); }
  int32_t getColumnCount() { return horizontal_.getCount(); }
  // Whether children have a margin of half the default gap where theirs is kUndefined.
  void setUseDefaultMargins(bool use);
  bool getUseDefaultMargins() const { return useDefaultMargins_; }
  // R.dimen.default_gap of Android, 8dp, in pixels.
  void setDefaultGap(int32_t gap);
  int32_t getDefaultGap() const { return defaultGap_; }
  void setAlignmentMode(AlignmentMode mode);
  AlignmentMode getAlignmentMode() const { return alignmentMode_; }
  // Whether the lines have to be in the order of their indices.
  void setRowOrderPreserved(bool preserved) { setOrderPreserved(vertical_, preserved); }
  bool isRowOrderPreserved() const { return vertical_.orderPreserved; }
  void setColumnOrderPreserved(bool preserved) { setOrderPreserved(horizontal_, preserved); }
  bool isColumnOrderPreserved() const { return horizontal_.orderPreserved; }

  void requestLayout() override;

 protected:
  std::shared_ptr<view::LayoutParams> generateDefaultLayoutParams() override;
  std::shared_ptr<view::LayoutParams> generateLayoutParams(
      const std::shared_ptr<view::LayoutParams>& source) override;
  // Throws where the params are of the right kind but have cells this grid does not.
  bool checkLayoutParams(const view::LayoutParams& params) const override;
  void onViewAdded(View& child) override;
  void onViewRemoved(View& child) override;
  void onSetLayoutParams(View& child) override;
  void onChildGoneChanged(View& child) override;

  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override;
  void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override;

 private:
  // How much room the children with the same cells and alignment need before and after the line
  // they are aligned to.
  struct Bounds {
    bool isBaseline = false;
    Int before, after, total;
    bool stretches = true;

    void reset();
    void include(Int newBefore, Int newAfter);
    Int size(bool least) const;
    Int getOffset(Int alignmentValue) const;
  };

  // That the line at `span.max` is at least `*value` after the one at `span.min`.
  struct Arc {
    Interval span;
    const Int* value;
    bool valid = true;
  };

  // The values for each different key. `index` has where that of each key given is.
  struct Groups {
    std::vector<size_t> index;
    std::vector<Interval> spans;
    std::vector<Bounds> bounds;
  };
  struct Links {
    std::vector<size_t> index;
    std::vector<Interval> spans;
    std::vector<Int> values;
  };

  // The rows or the columns. What it finds out is kept until invalidateValues, and what does not
  // depend on the sizes of the children until invalidateStructure.
  class Axis {
   public:
    Axis(GridLayout& owner, bool isHorizontal) : grid(owner), horizontal(isHorizontal) {}
    Axis(const Axis&) = delete;
    Axis& operator=(const Axis&) = delete;

    int32_t getCount();
    void setCount(int32_t count);
    Groups& getGroups();
    const std::vector<Int>& getMargins(bool leading);
    const std::vector<Int>& getLocations();
    Int getMeasure(MeasureSpec spec);
    void layout(Int size);
    void invalidateStructure();
    void invalidateValues();

    GridLayout& grid;
    const bool horizontal;
    int32_t definedCount = kUndefined;
    bool orderPreserved = true;

   private:
    int32_t getMaxIndex();
    void computeBounds();
    Links& getLinks(bool forward);
    std::vector<Arc>& getArcs();
    void createArcs();
    std::vector<Arc> sortArcs(const std::vector<Arc>& arcs);
    bool solve(std::vector<Int>& locations, bool dropsArcs = true);
    bool hasWeights();
    float getTotalWeight();
    void shareOutDelta(Int delta, float totalWeight);
    void solveAndDistributeSpace(std::vector<Int>& locations);
    Int measure(Int least, Int most);

    std::optional<int32_t> maxIndex_;
    std::optional<Groups> groups_;
    bool groupsValid_ = false;
    // Forward and backward.
    std::optional<Links> links_[2];
    bool linksValid_[2] = {false, false};
    // Trailing and leading.
    std::optional<std::vector<Int>> margins_[2];
    bool marginsValid_[2] = {false, false};
    std::optional<std::vector<Arc>> arcs_;
    std::optional<std::vector<Int>> locations_;
    bool locationsValid_ = false;
    std::optional<bool> hasWeights_;
    // What each child gets for its weight.
    std::vector<Int> deltas_;
    // What the arcs of the size of the grid point to.
    Int parentMin_ = 0;
    Int parentMax_ = -kMaxSize;
  };

  // Larger than any view, and small enough for sums of it.
  static constexpr int32_t kMaxSize = 100000;

  static LayoutParams& paramsOf(const View& child);
  static const Spec& specOf(const View& child, bool horizontal);
  static Int gravityOffset(Alignment alignment, const View& child, Int space);

  Axis& axisOf(bool horizontal) { return horizontal ? horizontal_ : vertical_; }
  void setCount(Axis& axis, int32_t count);
  void setOrderPreserved(Axis& axis, bool preserved);
  void checkSpec(const Spec& spec, bool horizontal) const;
  Int getOwnMargin(const View& child, bool horizontal, bool leading) const;
  Int getMargin(const View& child, bool horizontal, bool leading);
  Int getTotalMargin(const View& child, bool horizontal);
  Int getSizeWithMargins(const View& child, bool horizontal);
  void placeChildren();
  void placeChildrenIfNeeded();
  std::vector<Spec> getSpecs() const;
  void invalidateStructure();
  void invalidateValues();
  void findBaselines();
  Int alignmentValue(Alignment alignment, const View& child, Int size) const;
  void measureCells(MeasureSpec widthSpec, MeasureSpec heightSpec, bool firstPass);
  void measureInCells(View& child, MeasureSpec widthSpec, MeasureSpec heightSpec, Int width,
                      Int height);

  Axis horizontal_{*this, true};
  Axis vertical_{*this, false};
  Orientation orientation_ = Orientation::Horizontal;
  bool useDefaultMargins_ = false;
  AlignmentMode alignmentMode_ = AlignmentMode::Margins;
  Int defaultGap_;
  // The rows and columns the children were placed by, in pairs. An app may change those of params
  // without setting them again. None where the children have to be placed.
  std::optional<std::vector<Spec>> placedSpecs_;
  // How often onLayout() was called, as a child may have a platform lay this out again during it.
  uint32_t layouts_ = 0;
  // Of the children that have one and are aligned by it.
  std::unordered_map<const View*, Int> baselines_;
};

}  // namespace hydroid::view
