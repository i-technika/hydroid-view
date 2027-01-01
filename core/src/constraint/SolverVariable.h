// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, SolverVariable of ConstraintLayout 2.2.2.

#pragma once

#include <array>
#include <cstdint>
#include <vector>

namespace hydroid::view::constraint {

class ArrayRow;
class LinearSystem;

// How much an equation matters where not all of them can hold. A fixed one always has to.
struct Strength {
  static constexpr int32_t kNone = 0;
  static constexpr int32_t kLow = 1;
  static constexpr int32_t kMedium = 2;
  static constexpr int32_t kHigh = 3;
  static constexpr int32_t kHighest = 4;
  static constexpr int32_t kEquality = 5;
  static constexpr int32_t kBarrier = 6;
  static constexpr int32_t kCentering = 7;
  static constexpr int32_t kFixed = 8;
  static constexpr int32_t kCount = 9;
};

// An unknown of a LinearSystem: the position of a side of a widget, or a variable the system adds
// to turn an inequality into an equation (slack) or to let an equation be off (error).
class SolverVariable {
 public:
  enum class Type { Unknown, Unrestricted, Slack, Error };

  void reset();

  // Keep the rows that have this variable, which change when its definition or its value does.
  void addToRow(ArrayRow* row);
  void removeFromRow(ArrayRow* row);
  void updateReferencesWithNewDefinition(LinearSystem& system, const ArrayRow& definition);
  void setFinalValue(LinearSystem& system, float value);

  Type type = Type::Unknown;
  // Its place in the system, from 1, or -1 where it is in none.
  int32_t id = -1;
  // The row that defines it, or -1.
  int32_t definitionId = -1;
  int32_t strength = Strength::kNone;
  float computedValue = 0;
  bool isFinalValue = false;
  bool inGoal = false;
  int32_t usageInRowCount = 0;
  std::array<float, Strength::kCount> goalStrengths{};

 private:
  std::vector<ArrayRow*> rows_;
};

}  // namespace hydroid::view::constraint
