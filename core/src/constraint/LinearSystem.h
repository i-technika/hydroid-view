// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, LinearSystem of ConstraintLayout 2.2.2.

#pragma once

#include <cstddef>
#include <cstdint>
#include <deque>
#include <stdexcept>
#include <vector>

#include "ArrayRow.h"
#include "SolverVariable.h"
#include "hydroid/view/Int.h"

namespace hydroid::view::constraint {

class ConstraintAnchor;

// Equations and inequalities between positions, that it solves with the simplex method so that
// those of a greater strength hold before the others (the algorithm of Cassowary).
//
// Android's has synonyms and graph optimizers too, that its ConstraintLayout does not use.
class LinearSystem {
 public:
  // Equations that contradict what the system knows of itself. Android has a
  // NullPointerException there, and goes on with the values it has.
  class Error : public std::logic_error {
   public:
    using std::logic_error::logic_error;
  };

  LinearSystem() = default;
  LinearSystem(const LinearSystem&) = delete;
  LinearSystem& operator=(const LinearSystem&) = delete;

  // Takes all variables and rows away. It has the pointers of anchors until then.
  void reset();

  // The variable of an anchor, which gets in the system by this. Null for null.
  SolverVariable* createObjectVariable(ConstraintAnchor* anchor);
  SolverVariable& createErrorVariable(int32_t strength);
  Int getObjectVariableValue(const ConstraintAnchor& anchor) const;

  // a >= b + margin and a <= b + margin.
  void addGreaterThan(SolverVariable* a, SolverVariable* b, Int margin, int32_t strength);
  void addLowerThan(SolverVariable* a, SolverVariable* b, Int margin, int32_t strength);
  // a = b + margin.
  void addEquality(SolverVariable* a, SolverVariable* b, Int margin, int32_t strength);
  void addEquality(SolverVariable* a, int32_t value);
  // (a - b - marginA) * (1 - bias) = (c - d - marginB) * bias.
  void addCentering(SolverVariable* a, SolverVariable* b, Int marginA, float bias,
                    SolverVariable* c, SolverVariable* d, Int marginB, int32_t strength);
  // a = b + (c - d) * ratio.
  void addRatio(SolverVariable* a, SolverVariable* b, SolverVariable* c, SolverVariable* d,
                float ratio, int32_t strength);
  // a = c * percent.
  void addPercent(SolverVariable* a, SolverVariable* c, float percent);
  // The size from startA to endA is to that from startB to endB as their weights are.
  void addEqualMatchDimensions(float currentWeight, float totalWeights, float nextWeight,
                               SolverVariable* startA, SolverVariable* endA, SolverVariable* startB,
                               SolverVariable* endB);
  // The middle of at and ab = that of bt and bb + angleComponent.
  void addAngle(SolverVariable* at, SolverVariable* ab, SolverVariable* bt, SolverVariable* bb,
                float angleComponent);

  // Gives every variable its value.
  void minimize();

  // The row that defines a variable that has one.
  const ArrayRow& getDefinition(const SolverVariable& variable) const;

  // Whether a row became just a value since the last one was added.
  bool hasSimpleDefinition = false;

 private:
  ArrayRow& createRow();
  SolverVariable& createVariable(SolverVariable::Type type);
  void addId(SolverVariable& variable);
  void addInequality(SolverVariable& a, SolverVariable& b, Int margin, int32_t strength,
                     bool greater);
  void addConstraint(ArrayRow& row);
  void addRow(ArrayRow& row);
  void removeSimpleRows();
  void optimize();
  void enforceBasicFeasibility();
  void pivotRow(size_t index, SolverVariable& variable);
  void computeValues();

  // By id. The one of 0 is null.
  std::vector<SolverVariable*> variables_{nullptr};
  std::vector<ArrayRow*> rows_;
  PriorityGoalRow goal_;
  ArrayRow extraGoal_;
  std::vector<char> alreadyTested_;

  // What it lends out, up to the counts, and never moves.
  std::deque<SolverVariable> variablePool_;
  size_t usedVariables_ = 0;
  std::deque<ArrayRow> rowPool_;
  size_t usedRows_ = 0;
};

}  // namespace hydroid::view::constraint
