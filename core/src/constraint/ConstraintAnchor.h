// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintAnchor of ConstraintLayout 2.2.2.

#pragma once

#include <cstdint>
#include <limits>
#include <vector>

#include "SolverVariable.h"
#include "hydroid/view/Int.h"

namespace hydroid::view::constraint {

class ConstraintWidget;

// A side of a widget, or its baseline or its center, that can be connected to one of another
// widget. Widgets may be destroyed in any order: the anchors connected to one that is are not
// connected any more.
class ConstraintAnchor {
 public:
  enum class Type { Left, Top, Right, Bottom, Baseline, Center };

  static constexpr int32_t kNoGoneMargin = std::numeric_limits<int32_t>::min();

  ConstraintAnchor(ConstraintWidget& anchorOwner, Type anchorType)
      : owner(anchorOwner), type(anchorType) {}
  ConstraintAnchor(const ConstraintAnchor&) = delete;
  ConstraintAnchor& operator=(const ConstraintAnchor&) = delete;
  ~ConstraintAnchor();

  // Null resets it.
  void connect(ConstraintAnchor* anchor, int32_t newMargin, int32_t newGoneMargin = kNoGoneMargin);
  // Forgets those connected to it too, though they stay so.
  void reset();
  // Leaves the target, with those connected to this one and the margins as they are.
  void disconnect();
  bool isValidConnection(const ConstraintAnchor& anchor) const;

  ConstraintAnchor* getTarget() const { return target_; }
  bool isConnected() const { return target_ != nullptr; }
  // What applies as both widgets are: `margin`, `goneMargin`, or 0.
  Int getMargin() const;
  // The side across from this one, or null.
  ConstraintAnchor* getOpposite() const;

  const std::vector<ConstraintAnchor*>& getDependents() const { return dependents_; }
  bool hasDependents() const { return !dependents_.empty(); }
  bool hasCenteredDependents() const;

  // The position, where it is known with no need of the solver.
  void setFinalValue(Int value);
  Int getFinalValue() const { return finalValue_; }
  bool hasFinalValue() const { return hasFinalValue_; }
  void resetFinalResolution();

  ConstraintWidget& owner;
  const Type type;
  int32_t margin = 0;
  int32_t goneMargin = kNoGoneMargin;
  SolverVariable solverVariable;

 private:
  ConstraintAnchor* target_ = nullptr;
  std::vector<ConstraintAnchor*> dependents_;
  // All that have this one as their target.
  std::vector<ConstraintAnchor*> incoming_;
  Int finalValue_;
  bool hasFinalValue_ = false;
};

}  // namespace hydroid::view::constraint
