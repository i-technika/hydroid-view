// Copyright (C) 2015-2020 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ArrayRow, ArrayLinkedVariables and PriorityGoalRow of
// ConstraintLayout 2.2.2.

#include "ArrayRow.h"

#include <algorithm>
#include <cmath>

#include "FloatMath.h"
#include "LinearSystem.h"

namespace hydroid::view::constraint {
namespace {

constexpr float kRowEpsilon = 0.001f;
constexpr float kGoalEpsilon = 0.0001f;

using Strengths = std::array<float, Strength::kCount>;

// They compare from the greatest strength down.
bool isNegative(const Strengths& strengths) {
  for (size_t i = strengths.size(); i-- > 0;) {
    if (strengths[i] > 0) return false;
    if (strengths[i] < 0) return true;
  }
  return false;
}

bool isSmaller(const Strengths& a, const Strengths& b) {
  for (size_t i = a.size(); i-- > 0;) {
    if (a[i] == b[i]) continue;
    return a[i] < b[i];
  }
  return false;
}

bool isNew(const SolverVariable& variable) { return variable.usageInRowCount <= 1; }

}  // namespace

size_t RowVariables::indexOf(const SolverVariable& variable) const {
  const auto found =
      std::lower_bound(terms_.begin(), terms_.end(), variable.id,
                       [](const Term& term, int32_t id) { return term.variable->id < id; });
  return static_cast<size_t>(found - terms_.begin());
}

bool RowVariables::isAt(size_t index, const SolverVariable& variable) const {
  return index < terms_.size() && terms_[index].variable == &variable;
}

bool RowVariables::contains(const SolverVariable& variable) const {
  return isAt(indexOf(variable), variable);
}

float RowVariables::get(const SolverVariable& variable) const {
  const size_t index = indexOf(variable);
  return isAt(index, variable) ? terms_[index].value : 0;
}

void RowVariables::put(SolverVariable& variable, float value) {
  if (value == 0) {
    remove(variable, true);
    return;
  }
  const size_t index = indexOf(variable);
  if (isAt(index, variable)) {
    terms_[index].value = value;
    return;
  }
  terms_.insert(terms_.begin() + static_cast<std::ptrdiff_t>(index), Term{&variable, value});
  variable.usageInRowCount++;
  variable.addToRow(&row_);
}

void RowVariables::add(SolverVariable& variable, float value, bool removeFromDefinition) {
  if (value > -kRowEpsilon && value < kRowEpsilon) return;
  const size_t index = indexOf(variable);
  if (!isAt(index, variable)) {
    put(variable, value);
    return;
  }
  const float sum = terms_[index].value + value;
  if (sum > -kRowEpsilon && sum < kRowEpsilon) {
    remove(variable, removeFromDefinition);
  } else {
    terms_[index].value = sum;
  }
}

float RowVariables::remove(SolverVariable& variable, bool removeFromDefinition) {
  const size_t index = indexOf(variable);
  if (!isAt(index, variable)) return 0;
  const float value = terms_[index].value;
  terms_.erase(terms_.begin() + static_cast<std::ptrdiff_t>(index));
  if (removeFromDefinition) variable.removeFromRow(&row_);
  variable.usageInRowCount--;
  return value;
}

float RowVariables::use(const ArrayRow& definition, bool removeFromDefinition) {
  const float value = remove(*definition.key, removeFromDefinition);
  for (size_t i = 0; i < definition.variables.size(); i++) {
    const Term& term = definition.variables[i];
    add(*term.variable, term.value * value, removeFromDefinition);
  }
  return value;
}

void RowVariables::invert() {
  for (Term& term : terms_) term.value *= -1;
}

void RowVariables::divideByAmount(float amount) {
  for (Term& term : terms_) term.value /= amount;
}

// As on Android, it does not count down the uses of the variables.
void RowVariables::clear() {
  for (const Term& term : terms_) term.variable->removeFromRow(&row_);
  terms_.clear();
}

void ArrayRow::forget() {
  variables.forget();
  key = nullptr;
  constant = 0;
  isSimpleDefinition = false;
}

void ArrayRow::createRowDefinition(SolverVariable& a, int32_t value) {
  key = &a;
  a.computedValue = toFloat(value);
  constant = toFloat(value);
  isSimpleDefinition = true;
}

void ArrayRow::createRowEquals(SolverVariable& a, int32_t value) {
  constant = toFloat(value < 0 ? -Int(value) : Int(value));
  variables.put(a, value < 0 ? 1.0f : -1.0f);
}

void ArrayRow::createRowEquals(SolverVariable& a, SolverVariable& b, Int margin) {
  const float sign = margin < 0 ? -1.0f : 1.0f;
  if (margin != 0) constant = toFloat(margin < 0 ? -margin : margin);
  variables.put(a, -sign);
  variables.put(b, sign);
}

void ArrayRow::createRowGreaterThan(SolverVariable& a, SolverVariable& b, SolverVariable& slack,
                                    Int margin) {
  createRowEquals(a, b, margin);
  variables.put(slack, margin < 0 ? -1.0f : 1.0f);
}

void ArrayRow::createRowLowerThan(SolverVariable& a, SolverVariable& b, SolverVariable& slack,
                                  Int margin) {
  createRowEquals(a, b, margin);
  variables.put(slack, margin < 0 ? 1.0f : -1.0f);
}

void ArrayRow::createRowEqualMatchDimensions(float currentWeight, float totalWeights,
                                             float nextWeight, SolverVariable& startA,
                                             SolverVariable& endA, SolverVariable& startB,
                                             SolverVariable& endB) {
  constant = 0;
  if (totalWeights == 0 || currentWeight == nextWeight) {
    variables.put(startA, 1);
    variables.put(endA, -1);
    variables.put(endB, 1);
    variables.put(startB, -1);
  } else if (currentWeight == 0) {
    variables.put(startA, 1);
    variables.put(endA, -1);
  } else if (nextWeight == 0) {
    variables.put(startB, 1);
    variables.put(endB, -1);
  } else {
    const float current = currentWeight / totalWeights;
    const float next = nextWeight / totalWeights;
    const float weight = current / next;
    variables.put(startA, 1);
    variables.put(endA, -1);
    variables.put(endB, weight);
    variables.put(startB, -weight);
  }
}

void ArrayRow::createRowCentering(SolverVariable& a, SolverVariable& b, Int marginA, float bias,
                                  SolverVariable& c, SolverVariable& d, Int marginB) {
  if (&b == &c) {
    variables.put(a, 1);
    variables.put(d, 1);
    variables.put(b, -2);
    return;
  }
  if (bias == 0.5f) {
    variables.put(a, 1);
    variables.put(b, -1);
    variables.put(c, -1);
    variables.put(d, 1);
    if (marginA > 0 || marginB > 0) constant = toFloat(-marginA + marginB);
  } else if (bias <= 0) {
    variables.put(a, -1);
    variables.put(b, 1);
    constant = toFloat(marginA);
  } else if (bias >= 1) {
    variables.put(d, -1);
    variables.put(c, 1);
    constant = toFloat(-marginB);
  } else {
    variables.put(a, 1 * (1 - bias));
    variables.put(b, -1 * (1 - bias));
    variables.put(c, -1 * bias);
    variables.put(d, 1 * bias);
    if (marginA > 0 || marginB > 0) {
      const float before = toFloat(-marginA) * (1 - bias);
      const float after = toFloat(marginB) * bias;
      constant = before + after;
    }
  }
}

void ArrayRow::createRowDimensionPercent(SolverVariable& a, SolverVariable& c, float percent) {
  variables.put(a, -1);
  variables.put(c, percent);
}

void ArrayRow::createRowDimensionRatio(SolverVariable& a, SolverVariable& b, SolverVariable& c,
                                       SolverVariable& d, float ratio) {
  variables.put(a, -1);
  variables.put(b, 1);
  variables.put(c, ratio);
  variables.put(d, -ratio);
}

void ArrayRow::createRowWithAngle(SolverVariable& at, SolverVariable& ab, SolverVariable& bt,
                                  SolverVariable& bb, float angleComponent) {
  variables.put(bt, 0.5f);
  variables.put(bb, 0.5f);
  variables.put(at, -0.5f);
  variables.put(ab, -0.5f);
  constant = -angleComponent;
}

void ArrayRow::addErrors(LinearSystem& system, int32_t strength) {
  variables.put(system.createErrorVariable(strength), 1);
  variables.put(system.createErrorVariable(strength), -1);
}

bool ArrayRow::hasKeyVariable() const {
  return key && (key->type == SolverVariable::Type::Unrestricted || !(constant < 0));
}

void ArrayRow::ensurePositiveConstant() {
  if (constant < 0) {
    constant *= -1;
    variables.invert();
  }
}

bool ArrayRow::chooseSubject() {
  SolverVariable* candidate = chooseSubjectInVariables();
  if (candidate) pivot(*candidate);
  if (variables.size() == 0) isSimpleDefinition = true;
  return candidate != nullptr;
}

// An unrestricted variable, or else one with a negative factor. Of those the one with the smallest
// factor, or that is in no other row.
SolverVariable* ArrayRow::chooseSubjectInVariables() const {
  SolverVariable* unrestricted = nullptr;
  SolverVariable* restricted = nullptr;
  float unrestrictedAmount = 0;
  float restrictedAmount = 0;
  bool unrestrictedIsNew = false;
  bool restrictedIsNew = false;
  const auto consider = [](const RowVariables::Term& term, SolverVariable*& best, float& amount,
                           bool& bestIsNew) {
    const bool termIsNew = isNew(*term.variable);
    if (!best || amount > term.value || (!bestIsNew && termIsNew)) {
      best = term.variable;
      amount = term.value;
      bestIsNew = termIsNew;
    }
  };
  for (size_t i = 0; i < variables.size(); i++) {
    const RowVariables::Term& term = variables[i];
    if (term.variable->type == SolverVariable::Type::Unrestricted) {
      consider(term, unrestricted, unrestrictedAmount, unrestrictedIsNew);
    } else if (!unrestricted && term.value < 0) {
      consider(term, restricted, restrictedAmount, restrictedIsNew);
    }
  }
  return unrestricted ? unrestricted : restricted;
}

void ArrayRow::pivot(SolverVariable& variable) {
  if (key) {
    variables.put(*key, -1);
    key->definitionId = -1;
    key = nullptr;
  }
  const float amount = variables.remove(variable, true) * -1;
  key = &variable;
  if (amount == 1) return;
  constant = constant / amount;
  variables.divideByAmount(amount);
}

void ArrayRow::updateFromRow(LinearSystem& system, const ArrayRow& definition,
                             bool removeFromDefinition) {
  const float value = variables.use(definition, removeFromDefinition);
  constant += definition.constant * value;
  if (removeFromDefinition) definition.key->removeFromRow(this);
  if (key && variables.size() == 0) {
    isSimpleDefinition = true;
    system.hasSimpleDefinition = true;
  }
}

void ArrayRow::updateFromFinalVariable(LinearSystem& system, SolverVariable& variable,
                                       bool removeFromDefinition) {
  if (!variable.isFinalValue) return;
  const float value = variables.get(variable);
  constant += variable.computedValue * value;
  variables.remove(variable, removeFromDefinition);
  if (removeFromDefinition) variable.removeFromRow(this);
  if (variables.size() == 0) {
    isSimpleDefinition = true;
    system.hasSimpleDefinition = true;
  }
}

void ArrayRow::updateFromSystem(LinearSystem& system) {
  while (true) {
    toUpdate_.clear();
    for (size_t i = 0; i < variables.size(); i++) {
      SolverVariable* variable = variables[i].variable;
      if (variable->definitionId != -1 || variable->isFinalValue) toUpdate_.push_back(variable);
    }
    if (toUpdate_.empty()) break;
    for (SolverVariable* variable : toUpdate_) {
      if (variable->isFinalValue) {
        updateFromFinalVariable(system, *variable, true);
      } else {
        updateFromRow(system, system.getDefinition(*variable), true);
      }
    }
  }
  if (key && variables.size() == 0) {
    isSimpleDefinition = true;
    system.hasSimpleDefinition = true;
  }
}

void ArrayRow::initFromRow(const ArrayRow& row) {
  key = nullptr;
  variables.clear();
  for (size_t i = 0; i < row.variables.size(); i++) {
    variables.add(*row.variables[i].variable, row.variables[i].value, true);
  }
}

SolverVariable* ArrayRow::getPivotCandidate(const std::vector<char>& avoid) const {
  SolverVariable* candidate = nullptr;
  float smallest = 0;
  for (size_t i = 0; i < variables.size(); i++) {
    const RowVariables::Term& term = variables[i];
    if (!(term.value < smallest) || avoid[static_cast<size_t>(term.variable->id)]) continue;
    if (term.variable->type == SolverVariable::Type::Slack ||
        term.variable->type == SolverVariable::Type::Error) {
      smallest = term.value;
      candidate = term.variable;
    }
  }
  return candidate;
}

void PriorityGoalRow::addError(SolverVariable& error) {
  error.goalStrengths.fill(0);
  error.goalStrengths[static_cast<size_t>(error.strength)] = 1;
  addToGoal(error);
}

// Android means to keep them in the order of the ids, but compares the new one with itself, so
// that they stay in the order they come in.
void PriorityGoalRow::addToGoal(SolverVariable& variable) {
  goals_.push_back(&variable);
  variable.inGoal = true;
  variable.addToRow(this);
}

void PriorityGoalRow::removeGoal(SolverVariable& variable) {
  const auto found = std::find(goals_.begin(), goals_.end(), &variable);
  if (found == goals_.end()) return;
  goals_.erase(found);
  variable.inGoal = false;
}

SolverVariable* PriorityGoalRow::getPivotCandidate(const std::vector<char>& avoid) const {
  SolverVariable* pivot = nullptr;
  for (SolverVariable* variable : goals_) {
    if (avoid[static_cast<size_t>(variable->id)]) continue;
    if (pivot ? isSmaller(variable->goalStrengths, pivot->goalStrengths)
              : isNegative(variable->goalStrengths)) {
      pivot = variable;
    }
  }
  return pivot;
}

void PriorityGoalRow::updateFromRow(LinearSystem&, const ArrayRow& definition, bool) {
  if (!definition.key) return;
  const Strengths& others = definition.key->goalStrengths;
  for (size_t i = 0; i < definition.variables.size(); i++) {
    SolverVariable& variable = *definition.variables[i].variable;
    const float value = definition.variables[i].value;
    bool isNull = true;
    for (size_t j = 0; j < others.size(); j++) {
      const float added = others[j] * value;
      const float strength = variable.inGoal ? variable.goalStrengths[j] + added : added;
      const bool isZero = std::abs(strength) < kGoalEpsilon;
      variable.goalStrengths[j] = isZero ? 0 : strength;
      if (!isZero) isNull = false;
    }
    if (!variable.inGoal) {
      addToGoal(variable);
    } else if (isNull) {
      removeGoal(variable);
    }
  }
  removeGoal(*definition.key);
}

}  // namespace hydroid::view::constraint
