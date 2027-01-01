#include <gtest/gtest.h>

#include <memory>

#include "TestView.h"
#include "hydroid/view/FrameLayout.h"
#include "hydroid/view/Gravity.h"

using namespace hydroid::view;

namespace {

constexpr int32_t kMatch = LayoutParams::kMatchParent;
constexpr int32_t kWrap = LayoutParams::kWrapContent;

std::shared_ptr<FrameLayout::LayoutParams> params(int32_t width, int32_t height,
                                                  int32_t gravity = -1) {
  return std::make_shared<FrameLayout::LayoutParams>(width, height, gravity);
}

}  // namespace

TEST(FrameLayout, PutsChildrenWhereTheirGravitySays) {
  FrameLayout frame;
  frame.setPadding(10, 20, 30, 40);
  TestView child(20, 10);
  const auto place = [&](int32_t gravity) {
    const auto p = params(kWrap, kWrap, gravity);
    p->setMargins(1, 2, 3, 4);
    if (child.getParent()) {
      child.setLayoutParams(p);
    } else {
      frame.addView(&child, -1, p);
    }
    measureAndLayout(frame, 200, 100);
    return frameOf(child);
  };
  EXPECT_EQ(place(-1), (Frame{11, 22, 31, 32}));
  EXPECT_EQ(place(gravity::kRight | gravity::kBottom), (Frame{147, 46, 167, 56}));
  // 10 + (160 - 20) / 2 + 1 - 3, and 20 + (40 - 10) / 2 + 2 - 4.
  EXPECT_EQ(place(gravity::kCenter), (Frame{78, 33, 98, 43}));
  EXPECT_EQ(place(gravity::kEnd), (Frame{147, 22, 167, 32}));
  frame.setLayoutDirection(LayoutDirection::Rtl);
  EXPECT_EQ(place(gravity::kEnd), (Frame{11, 22, 31, 32}));
  EXPECT_EQ(place(-1), (Frame{147, 22, 167, 32}));
}

TEST(FrameLayout, IsAsLargeAsItsLargestChild) {
  FrameLayout frame;
  frame.setPadding(1, 1, 1, 1);
  TestView wide(50, 10);
  TestView tall(20, 40);
  TestView gone(500, 500);
  gone.setVisibility(Visibility::Gone);
  frame.addView(&wide, -1, params(kWrap, kWrap));
  frame.addView(&tall, -1, params(kWrap, kWrap));
  frame.addView(&gone, -1, params(kWrap, kWrap));
  measureAndLayout(frame, MeasureSpec::atMost(200), MeasureSpec::unspecified());
  EXPECT_EQ(frame.getWidth(), 52);
  EXPECT_EQ(frame.getHeight(), 42);

  frame.setMeasureAllChildren(true);
  frame.requestLayout();
  frame.measure(MeasureSpec::atMost(200), MeasureSpec::unspecified());
  EXPECT_EQ(frame.getMeasuredWidth(), 200);
  EXPECT_EQ(frame.getMeasuredHeight(), 502);
  EXPECT_EQ(frame.getMeasuredState(), 0x01000000);
}

// What Android gives, which has no padding below 0 here but for the size that it offers a child.
TEST(FrameLayout, HasNoPaddingBelowZeroAroundItsChildren) {
  FrameLayout frame;
  TestView wide(10, 20);
  TestView atEnd(10, 20);
  frame.addView(&wide, -1, params(158, kWrap));
  frame.addView(&atEnd, -1, params(kWrap, kWrap, gravity::kBottom | gravity::kEnd));
  frame.setPadding(-6, 24, 14, 13);
  measureAndLayout(frame, MeasureSpec::atMost(500), MeasureSpec::atMost(500));
  EXPECT_EQ(frameOf(frame), (Frame{0, 0, 172, 57}));
  EXPECT_EQ(frameOf(wide), (Frame{0, 24, 158, 44}));
  frame.setPadding(9, -2, -21, -18);
  measureAndLayout(frame, MeasureSpec::atMost(500), MeasureSpec::atMost(500));
  EXPECT_EQ(frameOf(frame), (Frame{0, 0, 167, 20}));
  EXPECT_EQ(frameOf(wide), (Frame{9, 0, 167, 20}));
  EXPECT_EQ(frameOf(atEnd), (Frame{157, 0, 167, 20}));

  wide.setLayoutParams(params(kMatch, kMatch));
  measureAndLayout(frame, 100, 50);
  EXPECT_EQ(frameOf(wide), (Frame{9, 0, 121, 70}));
  // Those that are measured again have the size of the frame without it.
  wide.wantedWidth = wide.wantedHeight = 300;
  atEnd.setLayoutParams(params(kMatch, kWrap));
  measureAndLayout(frame, MeasureSpec::atMost(100), MeasureSpec::atMost(50));
  EXPECT_EQ(frameOf(frame), (Frame{0, 0, 100, 50}));
  EXPECT_EQ(frameOf(wide), (Frame{9, 0, 100, 50}));
}

TEST(FrameLayout, GivesItsSizeToThoseThatMatchIt) {
  FrameLayout frame;
  TestView content(50, 30);
  TestView first(10, 10);
  TestView second(20, 20);
  frame.addView(&content, -1, params(kWrap, kWrap));
  frame.addView(&first, -1, params(kMatch, kMatch));
  frame.addView(&second, -1, params(kMatch, kWrap));
  measureAndLayout(frame, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(first), (Frame{0, 0, 50, 30}));
  EXPECT_EQ(frameOf(second), (Frame{0, 0, 50, 20}));
}

TEST(FrameLayout, LeavesASingleOneThatMatchesItAsItIs) {
  // As Android does, where the size of the frame comes from another child.
  FrameLayout frame;
  TestView content(50, 30);
  TestView matching(10, 10);
  frame.addView(&content, -1, params(kWrap, kWrap));
  frame.addView(&matching, -1, params(kMatch, kMatch));
  measureAndLayout(frame, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(matching), (Frame{0, 0, 10, 10}));
}
