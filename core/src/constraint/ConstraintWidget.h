// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintWidget of ConstraintLayout 2.2.2.

#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <string>

#include "ConstraintAnchor.h"
#include "LinearSystem.h"
#include "hydroid/view/Int.h"
#include "hydroid/view/View.h"

namespace hydroid::view::constraint {

class Barrier;
class ConstraintWidgetContainer;
class Guideline;
class VirtualLayout;

// What has a value for each orientation has it by these.
inline constexpr size_t kHorizontal = 0;
inline constexpr size_t kVertical = 1;

template <typename T>
using PerOrientation = std::array<T, 2>;

enum class Behaviour { Fixed, WrapContent, MatchConstraint, MatchParent };

// How a size of Behaviour::MatchConstraint is found.
enum class MatchStyle { Spread, Wrap, Percent, Ratio, RatioResolved };

enum class ChainStyle { Spread, SpreadInside, Packed };

// In which orientations a widget counts for the size of a container that wraps its content.
enum class WrapBehaviour { Included, HorizontalOnly, VerticalOnly, Skipped };

// What a ConstraintLayout knows of a child: how it is connected to others, and its position and
// size once the container has solved it. The size a view measures comes from a Measurer.
//
// Its positions leave the padding of the container out, except those of getX() and getY().
class ConstraintWidget {
 public:
  // A size for matchMin and matchMax: that of the content.
  static constexpr int32_t kWrap = -2;

  ConstraintWidget() = default;
  ConstraintWidget(const ConstraintWidget&) = delete;
  ConstraintWidget& operator=(const ConstraintWidget&) = delete;
  virtual ~ConstraintWidget();

  // The same object where it is one, or null.
  virtual ConstraintWidgetContainer* asContainer() { return nullptr; }
  virtual Guideline* asGuideline() { return nullptr; }
  virtual Barrier* asBarrier() { return nullptr; }
  virtual VirtualLayout* asVirtualLayout() { return nullptr; }

  // As new, and out of its container, but for the fields that say so.
  virtual void reset();

  // Null where the widget has no such one.
  virtual ConstraintAnchor* getAnchor(ConstraintAnchor::Type type);
  // The left or the top one, and the right or the bottom one.
  ConstraintAnchor& begin(size_t orientation) { return *sides[orientation * 2]; }
  ConstraintAnchor& end(size_t orientation) { return *sides[orientation * 2 + 1]; }

  // Connects even what does not fit, as an anchor to that of another kind.
  void immediateConnect(ConstraintAnchor::Type from, ConstraintWidget& target,
                        ConstraintAnchor::Type to, int32_t margin, int32_t goneMargin);
  // Only what fits, and takes away what is in the way of it.
  void connect(ConstraintAnchor& from, ConstraintAnchor& to, Int margin);
  void resetAnchors();
  // At `angle` degrees, from the top and clockwise, `radius` away from the center of `target`.
  void connectCircle(ConstraintWidget& target, float angle, int32_t radius);

  Int getX() const;
  Int getY() const;
  Int getSize(size_t orientation) const {
    return visibility == Visibility::Gone ? Int(0) : size[orientation];
  }
  Int getWidth() const { return getSize(kHorizontal); }
  Int getHeight() const { return getSize(kVertical); }
  // No less than the minimum.
  void setSize(size_t orientation, Int newSize) {
    size[orientation] = max(newSize, minSize[orientation]);
  }
  void setMinSize(size_t orientation, Int newSize) { minSize[orientation] = max(newSize, 0); }
  void setDimension(size_t orientation, Int from, Int to);
  void setMatchStyle(size_t orientation, MatchStyle style, int32_t min, int32_t max, float percent);
  // "W,16:9", "H,1.5", "4:3". Something else changes nothing, and none takes the ratio away.
  void setDimensionRatio(const std::string& ratio);
  // Whether it has a baseline goes by this as well.
  void setBaselineDistance(Int distance);

  bool isInChain(size_t orientation) const;
  bool hasDanglingDimension(size_t orientation) const;
  bool hasResolvedTargets(size_t orientation, Int length) const;
  bool hasDimensionOverride() const { return override_[0] != -1 || override_[1] != -1; }
  // Whether a barrier that leaves out the views that are gone takes it.
  virtual bool allowedInBarrier() const { return visibility != Visibility::Gone; }

  // Where the solver is not needed. The first one of each orientation stays.
  void setFinalFrame(size_t orientation, Int from, Int to);
  // Only the left or the top one.
  void setFinalStart(size_t orientation, Int from);
  void setFinalBaseline(Int value);
  virtual bool isResolved(size_t orientation) const;
  void resetFinalResolution();

  bool isMeasureRequested() const { return measureRequested && visibility != Visibility::Gone; }
  void setLastMeasureSpec(MeasureSpec widthSpec, MeasureSpec heightSpec);

  void createObjectVariables(LinearSystem& system);
  virtual void addToSolver(LinearSystem& system);
  virtual void updateFromSolver(LinearSystem& system);

  ConstraintAnchor left{*this, ConstraintAnchor::Type::Left};
  ConstraintAnchor top{*this, ConstraintAnchor::Type::Top};
  ConstraintAnchor right{*this, ConstraintAnchor::Type::Right};
  ConstraintAnchor bottom{*this, ConstraintAnchor::Type::Bottom};
  ConstraintAnchor baseline{*this, ConstraintAnchor::Type::Baseline};
  ConstraintAnchor center{*this, ConstraintAnchor::Type::Center};
  // For begin() and end(). A guideline has the same one for all.
  std::array<ConstraintAnchor*, 4> sides{&left, &right, &top, &bottom};

  ConstraintWidgetContainer* parent = nullptr;
  // The one it is of. Null for that of the layout itself. reset() leaves it.
  View* view = nullptr;

  Visibility visibility = Visibility::Visible;
  PerOrientation<Behaviour> behaviour{};
  PerOrientation<Int> position{};
  PerOrientation<Int> size{};
  PerOrientation<Int> minSize{};
  PerOrientation<int32_t> maxSize{kNoMax, kNoMax};
  PerOrientation<float> bias{0.5f, 0.5f};
  PerOrientation<float> weight{-1, -1};
  PerOrientation<ChainStyle> chainStyle{};
  // reset() leaves it.
  WrapBehaviour wrapBehaviour = WrapBehaviour::Included;
  float circleAngle = std::numeric_limits<float>::quiet_NaN();
  float dimensionRatio = 0;

  Int baselineDistance;
  // reset() leaves these two.
  bool hasBaseline = false;
  bool inPlaceholder = false;

  PerOrientation<MatchStyle> matchStyle{};
  PerOrientation<int32_t> matchMin{};
  PerOrientation<int32_t> matchMax{};
  PerOrientation<float> matchPercent{1, 1};
  // What the last addToSolver() took for the match style.
  PerOrientation<MatchStyle> resolvedMatchStyle{};

  PerOrientation<bool> inBarrier{};
  bool inVirtualLayout = false;
  // The next one of its chain, that the container finds.
  PerOrientation<ConstraintWidget*> nextInChain{};
  // The container gave it all of its size, so there is nothing to solve.
  PerOrientation<bool> solvedByParent{};

  bool measureRequested = true;
  // reset() leaves these three too.
  PerOrientation<bool> solvingPassDone{};
  MeasureSpec lastWidthSpec;
  MeasureSpec lastHeightSpec;

  // The orientation that the ratio is of: the width over the height for the horizontal one, the
  // height over the width for the vertical one. Any where it does not say.
  enum class RatioSide { Any, Horizontal, Vertical };
  RatioSide ratioSide = RatioSide::Any;

 private:
  static constexpr int32_t kNoMax = std::numeric_limits<int32_t>::max();

  // What applyConstraints() goes by: the widget in one orientation, and what the other one has to
  // do with it.
  struct Sizing {
    size_t orientation = kHorizontal;
    bool parentWraps = false;
    bool oppositeParentWraps = false;
    // Wraps its content itself, as a container.
    bool wrapsContent = false;
    Int length;
    bool useRatio = false;
    bool inChain = false;
    bool oppositeInChain = false;
    MatchStyle match = MatchStyle::Spread;
    MatchStyle oppositeMatch = MatchStyle::Spread;
    bool applyPosition = true;

    // Whether the solver finds the size.
    bool variable = false;
    int32_t min = 0;
    int32_t max = 0;
    int32_t wrapStrength = Strength::kEquality;
    // From is the left or the top, and to is the right or the bottom.
    SolverVariable* from = nullptr;
    SolverVariable* to = nullptr;
    SolverVariable* fromTarget = nullptr;
    SolverVariable* toTarget = nullptr;
    SolverVariable* parentFrom = nullptr;
    SolverVariable* parentTo = nullptr;
  };

  bool isChainHead(size_t orientation);
  bool hasDependencies() const;
  void setFrame(Int newLeft, Int newTop, Int newRight, Int newBottom);
  void setupDimensionRatio();
  // Whether that is all there is to add.
  bool addResolved(LinearSystem& system, const PerOrientation<bool>& parentWraps);
  void addCenter(LinearSystem& system);
  void applyConstraints(LinearSystem& system, Sizing& sizing);
  void applySize(LinearSystem& system, Sizing& sizing);
  // Between two targets. Whether there is more to add.
  bool applyBetween(LinearSystem& system, Sizing& sizing);

  PerOrientation<bool> resolved_{};
  // What a size came to be where that is not what the solver has, for the next solve. Or -1.
  PerOrientation<Int> override_{-1, -1};
  RatioSide resolvedRatioSide_ = RatioSide::Any;
  float resolvedRatio_ = 1;
};

}  // namespace hydroid::view::constraint
