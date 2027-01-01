// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, LinearSystem of ConstraintLayout 2.2.2.

#include "LinearSystem.h"

#include <limits>

#include "ConstraintAnchor.h"
#include "FloatMath.h"

namespace hydroid::view::constraint {
namespace {

SolverVariable& checked(SolverVariable* variable) {
  if (!variable) throw LinearSystem::Error("An equation of an anchor that is not there");
  return *variable;
}

bool isUnrestricted(const ArrayRow& row) {
  return row.key->type == SolverVariable::Type::Unrestricted;
}

}  // namespace

void LinearSystem::reset() {
  for (SolverVariable* variable : variables_) {
    if (variable) variable->reset();
  }
  variables_.assign(1, nullptr);
  for (size_t i = 0; i < usedRows_; i++) rowPool_[i].forget();
  extraGoal_.forget();
  goal_.clear();
  rows_.clear();
  usedVariables_ = 0;
  usedRows_ = 0;
  hasSimpleDefinition = false;
}

SolverVariable* LinearSystem::createObjectVariable(ConstraintAnchor* anchor) {
  if (!anchor) return nullptr;
  SolverVariable& variable = anchor->solverVariable;
  if (variable.id == -1) {
    addId(variable);
    variable.type = SolverVariable::Type::Unrestricted;
  }
  return &variable;
}

SolverVariable& LinearSystem::createErrorVariable(int32_t strength) {
  SolverVariable& variable = createVariable(SolverVariable::Type::Error);
  variable.strength = strength;
  goal_.addError(variable);
  return variable;
}

Int LinearSystem::getObjectVariableValue(const ConstraintAnchor& anchor) const {
  return Int::fromFloat(anchor.solverVariable.computedValue + 0.5f);
}

void LinearSystem::addGreaterThan(SolverVariable* a, SolverVariable* b, Int margin,
                                  int32_t strength) {
  addInequality(checked(a), checked(b), margin, strength, true);
}

void LinearSystem::addLowerThan(SolverVariable* a, SolverVariable* b, Int margin,
                                int32_t strength) {
  addInequality(checked(a), checked(b), margin, strength, false);
}

void LinearSystem::addInequality(SolverVariable& a, SolverVariable& b, Int margin, int32_t strength,
                                 bool greater) {
  ArrayRow& row = createRow();
  SolverVariable& slack = createVariable(SolverVariable::Type::Slack);
  if (greater) {
    row.createRowGreaterThan(a, b, slack, margin);
  } else {
    row.createRowLowerThan(a, b, slack, margin);
  }
  if (strength != Strength::kFixed) {
    const float slackValue = row.variables.get(slack);
    row.variables.put(createErrorVariable(strength), -slackValue);
  }
  addConstraint(row);
}

void LinearSystem::addEquality(SolverVariable* a, SolverVariable* b, Int margin, int32_t strength) {
  if (strength == Strength::kFixed && checked(b).isFinalValue && checked(a).definitionId == -1) {
    a->setFinalValue(*this, b->computedValue + toFloat(margin));
    return;
  }
  ArrayRow& row = createRow();
  row.createRowEquals(checked(a), checked(b), margin);
  if (strength != Strength::kFixed) row.addErrors(*this, strength);
  addConstraint(row);
}

void LinearSystem::addEquality(SolverVariable* a, int32_t value) {
  if (checked(a).definitionId == -1) {
    a->setFinalValue(*this, toFloat(value));
    return;
  }
  ArrayRow& definition = *rows_[static_cast<size_t>(a->definitionId)];
  if (definition.isSimpleDefinition || definition.variables.size() == 0) {
    definition.isSimpleDefinition = true;
    definition.constant = toFloat(value);
    return;
  }
  ArrayRow& row = createRow();
  row.createRowEquals(*a, value);
  addConstraint(row);
}

void LinearSystem::addCentering(SolverVariable* a, SolverVariable* b, Int marginA, float bias,
                                SolverVariable* c, SolverVariable* d, Int marginB,
                                int32_t strength) {
  ArrayRow& row = createRow();
  row.createRowCentering(checked(a), checked(b), marginA, bias, checked(c), checked(d), marginB);
  if (strength != Strength::kFixed) row.addErrors(*this, strength);
  addConstraint(row);
}

void LinearSystem::addRatio(SolverVariable* a, SolverVariable* b, SolverVariable* c,
                            SolverVariable* d, float ratio, int32_t strength) {
  ArrayRow& row = createRow();
  row.createRowDimensionRatio(checked(a), checked(b), checked(c), checked(d), ratio);
  if (strength != Strength::kFixed) row.addErrors(*this, strength);
  addConstraint(row);
}

void LinearSystem::addPercent(SolverVariable* a, SolverVariable* c, float percent) {
  ArrayRow& row = createRow();
  row.createRowDimensionPercent(checked(a), checked(c), percent);
  addConstraint(row);
}

void LinearSystem::addEqualMatchDimensions(float currentWeight, float totalWeights,
                                           float nextWeight, SolverVariable* startA,
                                           SolverVariable* endA, SolverVariable* startB,
                                           SolverVariable* endB) {
  ArrayRow& row = createRow();
  row.createRowEqualMatchDimensions(currentWeight, totalWeights, nextWeight, checked(startA),
                                    checked(endA), checked(startB), checked(endB));
  addConstraint(row);
}

void LinearSystem::addAngle(SolverVariable* at, SolverVariable* ab, SolverVariable* bt,
                            SolverVariable* bb, float angleComponent) {
  ArrayRow& row = createRow();
  row.createRowWithAngle(checked(at), checked(ab), checked(bt), checked(bb), angleComponent);
  addConstraint(row);
}

void LinearSystem::minimize() {
  if (goal_.hasGoals()) {
    enforceBasicFeasibility();
    optimize();
  }
  computeValues();
}

const ArrayRow& LinearSystem::getDefinition(const SolverVariable& variable) const {
  const size_t index = static_cast<size_t>(variable.definitionId);
  if (index >= rows_.size() || rows_[index]->key != &variable) {
    throw Error("A variable has lost the row that defines it");
  }
  return *rows_[index];
}

ArrayRow& LinearSystem::createRow() {
  if (usedRows_ == rowPool_.size()) rowPool_.emplace_back();
  return rowPool_[usedRows_++];
}

SolverVariable& LinearSystem::createVariable(SolverVariable::Type type) {
  if (usedVariables_ == variablePool_.size()) variablePool_.emplace_back();
  SolverVariable& variable = variablePool_[usedVariables_++];
  addId(variable);
  variable.type = type;
  return variable;
}

void LinearSystem::addId(SolverVariable& variable) {
  variable.id = static_cast<int32_t>(variables_.size());
  variables_.push_back(&variable);
}

void LinearSystem::addConstraint(ArrayRow& row) {
  bool added = false;
  if (!row.isSimpleDefinition) {
    row.updateFromSystem(*this);
    if (row.isEmpty()) return;
    row.ensurePositiveConstant();
    if (!row.chooseSubject()) {
      row.key = &createVariable(SolverVariable::Type::Slack);
      const size_t count = rows_.size();
      addRow(row);
      if (rows_.size() == count + 1) {
        added = true;
        // Android minimizes the new variable here. As no factor of the row is negative (one that is
        // would have been picked), there is nothing to do for that. But the uses that the row to
        // minimize adds to the variables have a part in what other rows pick.
        extraGoal_.initFromRow(row);
      }
    }
    if (!row.hasKeyVariable()) return;
  }
  if (!added) addRow(row);
}

void LinearSystem::addRow(ArrayRow& row) {
  if (row.isSimpleDefinition) {
    row.key->setFinalValue(*this, row.constant);
  } else {
    row.key->definitionId = static_cast<int32_t>(rows_.size());
    rows_.push_back(&row);
    row.key->updateReferencesWithNewDefinition(*this, row);
  }
  if (hasSimpleDefinition) removeSimpleRows();
}

void LinearSystem::removeSimpleRows() {
  size_t i = 0;
  while (i < rows_.size()) {
    if (!rows_[i]->isSimpleDefinition) {
      i++;
      continue;
    }
    rows_[i]->key->setFinalValue(*this, rows_[i]->constant);
    rows_.erase(rows_.begin() + static_cast<std::ptrdiff_t>(i));
    for (size_t j = i; j < rows_.size(); j++) {
      int32_t& definitionId = rows_[j]->key->definitionId;
      if (definitionId == static_cast<int32_t>(j + 1)) definitionId = static_cast<int32_t>(j);
    }
  }
  hasSimpleDefinition = false;
}

void LinearSystem::optimize() {
  alreadyTested_.assign(variables_.size(), 0);
  const size_t maxTries = 2 * variables_.size();
  for (size_t tries = 1; tries < maxTries; tries++) {
    SolverVariable* candidate = goal_.getPivotCandidate(alreadyTested_);
    if (!candidate) return;
    alreadyTested_[static_cast<size_t>(candidate->id)] = 1;

    float min = std::numeric_limits<float>::max();
    size_t pivotIndex = rows_.size();
    for (size_t i = 0; i < rows_.size(); i++) {
      const ArrayRow& row = *rows_[i];
      if (isUnrestricted(row) || row.isSimpleDefinition) continue;
      const float factor = row.variables.get(*candidate);
      if (factor < 0) {
        const float value = -row.constant / factor;
        if (value < min) {
          min = value;
          pivotIndex = i;
        }
      }
    }
    if (pivotIndex < rows_.size()) pivotRow(pivotIndex, *candidate);
  }
}

// Android compares the strengths of the candidates, which are always 0 there, so that it takes the
// first one it finds.
void LinearSystem::enforceBasicFeasibility() {
  const auto pivotFirst = [this] {
    for (size_t i = 0; i < rows_.size(); i++) {
      const ArrayRow& row = *rows_[i];
      if (isUnrestricted(row) || row.isSimpleDefinition || !(row.constant < 0)) continue;
      for (size_t j = 0; j < row.variables.size(); j++) {
        if (row.variables[j].value <= 0) continue;
        pivotRow(i, *row.variables[j].variable);
        return true;
      }
    }
    return false;
  };
  size_t tries = 0;
  do {
    tries++;
  } while (pivotFirst() && tries <= variables_.size() / 2);
}

void LinearSystem::pivotRow(size_t index, SolverVariable& variable) {
  ArrayRow& row = *rows_[index];
  row.key->definitionId = -1;
  row.pivot(variable);
  row.key->definitionId = static_cast<int32_t>(index);
  row.key->updateReferencesWithNewDefinition(*this, row);
}

void LinearSystem::computeValues() {
  for (const ArrayRow* row : rows_) row->key->computedValue = row->constant;
}

}  // namespace hydroid::view::constraint
