// Copyright (C) 2015-2020 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ArrayRow, ArrayLinkedVariables and PriorityGoalRow of
// ConstraintLayout 2.2.2.

#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

#include "SolverVariable.h"
#include "hydroid/view/Int.h"

namespace hydroid::view::constraint {

// The variables of a row with their factors, in the order of the ids. Android links them through
// arrays, which gives the same order.
class RowVariables {
 public:
  struct Term {
    SolverVariable* variable;
    float value;
  };

  explicit RowVariables(ArrayRow& row) : row_(row) {}

  size_t size() const { return terms_.size(); }
  const Term& operator[](size_t index) const { return terms_[index]; }
  bool contains(const SolverVariable& variable) const;
  float get(const SolverVariable& variable) const;

  void put(SolverVariable& variable, float value);
  // Adds to the factor. One that is about 0 is taken away.
  void add(SolverVariable& variable, float value, bool removeFromDefinition);
  float remove(SolverVariable& variable, bool removeFromDefinition);
  // Puts the definition of a variable in its place, and gives the factor it had.
  float use(const ArrayRow& definition, bool removeFromDefinition);
  void invert();
  void divideByAmount(float amount);
  void clear();
  // clear(), without a word to the variables, which may be gone.
  void forget() { terms_.clear(); }

 private:
  size_t indexOf(const SolverVariable& variable) const;
  bool isAt(size_t index, const SolverVariable& variable) const;

  ArrayRow& row_;
  std::vector<Term> terms_;
};

// An equation of a LinearSystem: key = constant + the sum of the variables with their factors.
class ArrayRow {
 public:
  ArrayRow() : variables(*this) {}
  virtual ~ArrayRow() = default;
  ArrayRow(const ArrayRow&) = delete;
  ArrayRow& operator=(const ArrayRow&) = delete;

  // Makes it new, once the variables have been reset.
  void forget();

  void createRowDefinition(SolverVariable& a, int32_t value);
  void createRowEquals(SolverVariable& a, int32_t value);
  void createRowEquals(SolverVariable& a, SolverVariable& b, Int margin);
  void createRowGreaterThan(SolverVariable& a, SolverVariable& b, SolverVariable& slack,
                            Int margin);
  void createRowLowerThan(SolverVariable& a, SolverVariable& b, SolverVariable& slack, Int margin);
  void createRowEqualMatchDimensions(float currentWeight, float totalWeights, float nextWeight,
                                     SolverVariable& startA, SolverVariable& endA,
                                     SolverVariable& startB, SolverVariable& endB);
  void createRowCentering(SolverVariable& a, SolverVariable& b, Int marginA, float bias,
                          SolverVariable& c, SolverVariable& d, Int marginB);
  void createRowDimensionPercent(SolverVariable& a, SolverVariable& c, float percent);
  void createRowDimensionRatio(SolverVariable& a, SolverVariable& b, SolverVariable& c,
                               SolverVariable& d, float ratio);
  void createRowWithAngle(SolverVariable& at, SolverVariable& ab, SolverVariable& bt,
                          SolverVariable& bb, float angleComponent);
  void addErrors(LinearSystem& system, int32_t strength);

  bool hasKeyVariable() const;
  bool isEmpty() const { return !key && constant == 0 && variables.size() == 0; }
  void ensurePositiveConstant();
  // Picks the key. False where there is none to pick.
  bool chooseSubject();
  void pivot(SolverVariable& variable);
  void updateFromSystem(LinearSystem& system);
  void initFromRow(const ArrayRow& row);

  // The variable to make a key of next, in a row to minimize, or null. `avoid` is by id.
  virtual SolverVariable* getPivotCandidate(const std::vector<char>& avoid) const;
  virtual void updateFromRow(LinearSystem& system, const ArrayRow& definition,
                             bool removeFromDefinition);
  void updateFromFinalVariable(LinearSystem& system, SolverVariable& variable,
                               bool removeFromDefinition);

  SolverVariable* key = nullptr;
  float constant = 0;
  // Whether it is just key = constant.
  bool isSimpleDefinition = false;
  RowVariables variables;

 private:
  SolverVariable* chooseSubjectInVariables() const;

  std::vector<SolverVariable*> toUpdate_;
};

// What a LinearSystem makes as small as it can: the error variables, those of a greater strength
// before all others.
class PriorityGoalRow final : public ArrayRow {
 public:
  bool hasGoals() const { return !goals_.empty(); }
  void clear() { goals_.clear(); }
  void addError(SolverVariable& error);

  SolverVariable* getPivotCandidate(const std::vector<char>& avoid) const override;
  void updateFromRow(LinearSystem& system, const ArrayRow& definition,
                     bool removeFromDefinition) override;

 private:
  void addToGoal(SolverVariable& variable);
  void removeGoal(SolverVariable& variable);

  std::vector<SolverVariable*> goals_;
};

}  // namespace hydroid::view::constraint
