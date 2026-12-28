#include <gtest/gtest.h>

#include "hydroid/view/Gravity.h"

using hydroid::view::LayoutDirection;
namespace gravity = hydroid::view::gravity;

TEST(Gravity, StartAndEndFollowTheDirection) {
  EXPECT_EQ(gravity::getAbsolute(gravity::kStart, LayoutDirection::Ltr), gravity::kLeft);
  EXPECT_EQ(gravity::getAbsolute(gravity::kStart, LayoutDirection::Rtl), gravity::kRight);
  EXPECT_EQ(gravity::getAbsolute(gravity::kEnd, LayoutDirection::Ltr), gravity::kRight);
  EXPECT_EQ(gravity::getAbsolute(gravity::kEnd, LayoutDirection::Rtl), gravity::kLeft);
  EXPECT_EQ(gravity::getAbsolute(gravity::kEnd | gravity::kBottom, LayoutDirection::Rtl),
            gravity::kLeft | gravity::kBottom);
}

TEST(Gravity, LeftAndRightStay) {
  EXPECT_EQ(gravity::getAbsolute(gravity::kLeft, LayoutDirection::Rtl), gravity::kLeft);
  EXPECT_EQ(gravity::getAbsolute(gravity::kCenter, LayoutDirection::Rtl), gravity::kCenter);
}
