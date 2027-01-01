#include <gtest/gtest.h>

#include "hydroid/view/LayoutParams.h"

using hydroid::view::LayoutDirection;
using hydroid::view::MarginLayoutParams;

TEST(MarginLayoutParams, StartAndEndTakeThePlaceOfLeftAndRight) {
  MarginLayoutParams params(0, 0);
  params.setMargins(1, 2, 3, 4);
  params.setMarginStart(10);
  params.resolveLayoutDirection(LayoutDirection::Ltr);
  EXPECT_EQ(params.leftMargin, 10);
  // The end margin is not given, which makes it 0 and not the right one.
  EXPECT_EQ(params.rightMargin, 0);

  params.resolveLayoutDirection(LayoutDirection::Rtl);
  EXPECT_EQ(params.leftMargin, 0);
  EXPECT_EQ(params.rightMargin, 10);
}

TEST(MarginLayoutParams, LeftAndRightStayWithoutStartAndEnd) {
  MarginLayoutParams params(0, 0);
  params.setMargins(1, 2, 3, 4);
  params.resolveLayoutDirection(LayoutDirection::Rtl);
  EXPECT_EQ(params.leftMargin, 1);
  EXPECT_EQ(params.rightMargin, 3);
  EXPECT_EQ(params.getMarginStart(), 3);
  EXPECT_EQ(params.getMarginEnd(), 1);
}
