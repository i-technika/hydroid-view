#include <gtest/gtest.h>

#include <cmath>
#include <cstdint>
#include <limits>

#include "hydroid/view/Int.h"

using hydroid::view::Int;

namespace {

constexpr int32_t kMax = std::numeric_limits<int32_t>::max();
constexpr int32_t kMin = std::numeric_limits<int32_t>::min();

}  // namespace

TEST(Int, WrapsAroundAsInJava) {
  EXPECT_EQ(Int(kMax) + 1, kMin);
  EXPECT_EQ(1 + Int(kMax), kMin);
  EXPECT_EQ(Int(kMin) - 1, kMax);
  EXPECT_EQ(0 - Int(kMin), kMin);
  EXPECT_EQ(-Int(kMin), kMin);
  EXPECT_EQ(Int(0x01000000) << 16, 0);
  EXPECT_EQ(Int(-1) << 16, -65536);
}

TEST(Int, FromFloatIsTheCastOfJava) {
  EXPECT_EQ(Int::fromFloat(2.9f), 2);
  EXPECT_EQ(Int::fromFloat(-2.9f), -2);
  EXPECT_EQ(Int::fromFloat(3e9f), kMax);
  EXPECT_EQ(Int::fromFloat(-3e9f), kMin);
  EXPECT_EQ(Int::fromFloat(std::nanf("")), 0);
}
