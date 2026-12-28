// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, SolverVariable of ConstraintLayout 2.2.2.

#include "SolverVariable.h"

#include <algorithm>
#include <cstddef>

#include "ArrayRow.h"

namespace hydroid::view::constraint {

void SolverVariable::reset() {
  type = Type::Unknown;
  id = -1;
  definitionId = -1;
  strength = Strength::kNone;
  computedValue = 0;
  isFinalValue = false;
  inGoal = false;
  usageInRowCount = 0;
  goalStrengths.fill(0);
  rows_.clear();
}

void SolverVariable::addToRow(ArrayRow* row) {
  if (std::find(rows_.begin(), rows_.end(), row) == rows_.end()) rows_.push_back(row);
}

void SolverVariable::removeFromRow(ArrayRow* row) {
  const auto found = std::find(rows_.begin(), rows_.end(), row);
  if (found != rows_.end()) rows_.erase(found);
}

void SolverVariable::updateReferencesWithNewDefinition(LinearSystem& system,
                                                       const ArrayRow& definition) {
  const size_t count = rows_.size();
  for (size_t i = 0; i < count; i++) rows_[i]->updateFromRow(system, definition, false);
  rows_.clear();
}

void SolverVariable::setFinalValue(LinearSystem& system, float value) {
  computedValue = value;
  isFinalValue = true;
  definitionId = -1;
  const size_t count = rows_.size();
  for (size_t i = 0; i < count; i++) rows_[i]->updateFromFinalVariable(system, *this, false);
  rows_.clear();
}

}  // namespace hydroid::view::constraint
