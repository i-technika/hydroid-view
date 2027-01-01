#include <gtest/gtest.h>

#include <array>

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

TEST(Gravity, PutsASizeInAContainer) {
  const gravity::Rect container{10, 20, 110, 60};
  const auto apply = [&container](int32_t gravity, int32_t width, int32_t height) {
    const gravity::Rect rect =
        gravity::apply(gravity, width, height, container, LayoutDirection::Rtl);
    return std::array<int32_t, 4>{rect.left, rect.top, rect.right, rect.bottom};
  };
  using Sides = std::array<int32_t, 4>;
  EXPECT_EQ(apply(gravity::kLeft | gravity::kTop, 5, 6), (Sides{10, 20, 15, 26}));
  EXPECT_EQ(apply(gravity::kStart | gravity::kBottom, 5, 6), (Sides{105, 54, 110, 60}));
  EXPECT_EQ(apply(gravity::kCenter, 20, 10), (Sides{50, 35, 70, 45}));
  EXPECT_EQ(apply(gravity::kFill, 5, 6), (Sides{10, 20, 110, 60}));
  EXPECT_EQ(apply(gravity::kLeft | gravity::kCenterVertical, 200, 80), (Sides{10, 0, 210, 80}));
  EXPECT_EQ(apply(gravity::kLeft | gravity::kCenterVertical | gravity::kClipHorizontal |
                      gravity::kClipVertical,
                  200, 80),
            (Sides{10, 20, 110, 60}));
}
