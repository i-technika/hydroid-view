#include <gtest/gtest.h>

#include <memory>
#include <stdexcept>

#include "TestView.h"
#include "hydroid/view/LinearLayout.h"

using namespace hydroid::view;

namespace {

constexpr int32_t kMatch = LayoutParams::kMatchParent;
constexpr int32_t kWrap = LayoutParams::kWrapContent;
constexpr auto kUnspecified = MeasureSpec::unspecified();

std::shared_ptr<LinearLayout::LayoutParams> params(int32_t width, int32_t height, float weight = 0,
                                                   int32_t gravity = -1) {
  auto result = std::make_shared<LinearLayout::LayoutParams>(width, height, weight);
  result->gravity = gravity;
  return result;
}

class Vertical : public LinearLayout {
 public:
  Vertical() { setOrientation(Orientation::Vertical); }
};

class Failing : public View {
 public:
  // The measure that fails, of those from now on.
  int failsAt = 0;

 protected:
  void onMeasure(MeasureSpec, MeasureSpec) override {
    if (--failsAt == 0) throw std::runtime_error("Cannot be measured");
    setMeasuredDimension(10, 10);
  }
};

}  // namespace

TEST(LinearLayout, PutsChildrenInARow) {
  LinearLayout row;
  row.setPadding(1, 2, 3, 4);
  TestView a(10, 10);
  TestView gone(10, 10);
  TestView b(20, 5);
  gone.setVisibility(Visibility::Gone);
  const auto withMargins = params(kWrap, kWrap);
  withMargins->setMargins(5, 6, 7, 8);
  row.addView(&a);
  row.addView(&gone);
  row.addView(&b, -1, withMargins);
  measureAndLayout(row, kUnspecified, kUnspecified);
  EXPECT_EQ(frameOf(a), (Frame{1, 2, 11, 12}));
  EXPECT_EQ(frameOf(b), (Frame{16, 8, 36, 13}));
  EXPECT_EQ(frameOf(row), (Frame{0, 0, 46, 25}));

  row.setLayoutDirection(LayoutDirection::Rtl);
  measureAndLayout(row, 100, 50);
  // From the right: the padding of 3, a, and then the right margin of b.
  EXPECT_EQ(frameOf(a), (Frame{87, 2, 97, 12}));
  EXPECT_EQ(frameOf(b), (Frame{60, 8, 80, 13}));
}

TEST(LinearLayout, PutsChildrenInAColumn) {
  Vertical column;
  TestView a(10, 10);
  TestView b(20, 5);
  column.addView(&a, -1, params(kWrap, kWrap, 0, gravity::kEnd));
  column.addView(&b, -1, params(kWrap, kWrap, 0, gravity::kCenterHorizontal));
  column.setGravity(gravity::kBottom);
  measureAndLayout(column, 100, 50);
  EXPECT_EQ(frameOf(a), (Frame{90, 35, 100, 45}));
  EXPECT_EQ(frameOf(b), (Frame{40, 45, 60, 50}));
  column.setGravity(gravity::kCenterVertical);
  measureAndLayout(column, 100, 50);
  EXPECT_EQ(a.getTop(), 17);
}

TEST(LinearLayout, SharesWhatIsLeftByWeight) {
  LinearLayout row;
  row.setBaselineAligned(false);
  TestView fixed(10, 10);
  TestView one(50, 10);
  TestView two(50, 10);
  const auto withMargins = params(0, kWrap, 2);
  withMargins->setMargins(3, 0, 4, 0);
  row.addView(&fixed);
  row.addView(&one, -1, params(0, kWrap, 1));
  row.addView(&two, -1, withMargins);
  measureAndLayout(row, 100, 20);
  // 100 - 10 - 7 is 83: a third is 27, and the rest goes to the last.
  EXPECT_EQ(frameOf(one), (Frame{10, 0, 37, 10}));
  EXPECT_EQ(frameOf(two), (Frame{40, 0, 96, 10}));
  // Not measured before its share was known.
  EXPECT_EQ(one.measureCount, 1);

  row.setWeightSum(6);
  row.requestLayout();
  measureAndLayout(row, 100, 20);
  EXPECT_EQ(one.getWidth(), 13);
  EXPECT_EQ(two.getWidth(), 28);
}

TEST(LinearLayout, AddsTheShareToAChildWithASize) {
  Vertical column;
  TestView a(10, 10);
  TestView b(10, 30);
  column.addView(&a, -1, params(kWrap, kWrap, 1));
  column.addView(&b, -1, params(kWrap, kWrap, 1));
  measureAndLayout(column, 100, 100);
  EXPECT_EQ(a.getHeight(), 40);
  EXPECT_EQ(b.getHeight(), 60);
  // And takes away from both what is missing: b is 20 at first, as it can have no more.
  measureAndLayout(column, 100, 20);
  EXPECT_EQ(a.getHeight(), 5);
  EXPECT_EQ(b.getHeight(), 15);
}

TEST(LinearLayout, WrapsChildrenThatHaveOnlyAWeight) {
  Vertical column;
  TestView a(10, 10);
  TestView b(10, 30);
  column.addView(&a, -1, params(kWrap, 0, 1));
  column.addView(&b, -1, params(kWrap, 0, 1));
  measureAndLayout(column, MeasureSpec::atMost(100), MeasureSpec::atMost(100));
  EXPECT_EQ(column.getHeight(), 40);
  EXPECT_EQ(a.getHeight(), 20);
  EXPECT_EQ(b.getHeight(), 20);
  // The params are as the caller made them.
  EXPECT_EQ(a.getLayoutParams()->height, 0);
}

TEST(LinearLayout, AlignsBaselines) {
  LinearLayout row;
  TestView small(10, 10, 8);
  TestView large(10, 30, 24);
  TestView none(10, 12);
  row.addView(&small);
  row.addView(&large);
  row.addView(&none);
  measureAndLayout(row, kUnspecified, kUnspecified);
  EXPECT_EQ(small.getTop(), 16);
  EXPECT_EQ(large.getTop(), 0);
  EXPECT_EQ(none.getTop(), 0);
  EXPECT_EQ(row.getHeight(), 30);

  row.setGravity(gravity::kBottom);
  measureAndLayout(row, 100, 50);
  // 6 is the larger of the two below a baseline, 2 that of the small one.
  EXPECT_EQ(large.getTop(), 20);
  EXPECT_EQ(small.getTop(), 36);

  row.setBaselineAligned(false);
  row.requestLayout();
  measureAndLayout(row, 100, 50);
  EXPECT_EQ(small.getTop(), 40);
}

// As in Android, where the height the baselines need is only used if every child matches the row's.
TEST(LinearLayout, GrowsForTheBaselinesOfThoseThatMatchItsHeight) {
  LinearLayout row;
  TestView above(10, 20, 20);
  TestView below(10, 20, 0);
  row.addView(&above);
  row.addView(&below);
  measureAndLayout(row, kUnspecified, kUnspecified);
  EXPECT_EQ(row.getHeight(), 20);
  EXPECT_EQ(below.getTop(), 20);

  above.setLayoutParams(params(kWrap, kMatch));
  below.setLayoutParams(params(kWrap, kMatch));
  measureAndLayout(row, kUnspecified, kUnspecified);
  EXPECT_EQ(row.getHeight(), 40);
  EXPECT_EQ(frameOf(above), (Frame{0, 0, 10, 40}));
  EXPECT_EQ(frameOf(below), (Frame{10, 0, 20, 40}));
}

TEST(LinearLayout, HasTheBaselineOfAChild) {
  Vertical column;
  TestView first(10, 10);
  TestView second(10, 10, 7);
  column.addView(&first);
  column.addView(&second);
  EXPECT_EQ(column.getBaseline(), -1);
  EXPECT_THROW(column.setBaselineAlignedChildIndex(2), std::out_of_range);
  column.setBaselineAlignedChildIndex(1);
  measureAndLayout(column, 100, 100);
  EXPECT_EQ(column.getBaseline(), 17);
  column.setGravity(gravity::kBottom);
  EXPECT_EQ(column.getBaseline(), 87);
  EXPECT_THROW(column.setBaselineAlignedChildIndex(-2), std::out_of_range);
  column.setBaselineAlignedChildIndex(-1);
  EXPECT_EQ(column.getBaselineAlignedChildIndex(), -1);
  EXPECT_EQ(column.getBaseline(), -1);
}

TEST(LinearLayout, GivesItsWidthToThoseThatMatchIt) {
  Vertical column;
  TestView content(50, 10);
  TestView line(5, 1);
  column.addView(&content, -1, params(kWrap, kWrap));
  column.addView(&line, -1, params(kMatch, kWrap));
  measureAndLayout(column, MeasureSpec::atMost(200), kUnspecified);
  EXPECT_EQ(column.getWidth(), 50);
  EXPECT_EQ(frameOf(line), (Frame{0, 10, 50, 11}));
}

TEST(LinearLayout, MakesRoomForDividers) {
  LinearLayout row;
  row.setDividerSize(2, 3);
  row.setShowDividers(LinearLayout::kShowDividerBeginning | LinearLayout::kShowDividerMiddle |
                      LinearLayout::kShowDividerEnd);
  TestView a(10, 10);
  TestView b(10, 10);
  row.addView(&a);
  row.addView(&b);
  measureAndLayout(row, kUnspecified, kUnspecified);
  EXPECT_EQ(row.getWidth(), 26);
  EXPECT_EQ(a.getLeft(), 2);
  EXPECT_EQ(b.getLeft(), 14);

  row.setShowDividers(LinearLayout::kShowDividerMiddle);
  row.setLayoutDirection(LayoutDirection::Rtl);
  measureAndLayout(row, kUnspecified, kUnspecified);
  EXPECT_EQ(row.getWidth(), 22);
  EXPECT_EQ(b.getLeft(), 0);
  EXPECT_EQ(a.getLeft(), 12);
}

TEST(LinearLayout, MeasuresWithTheLargestChild) {
  LinearLayout row;
  row.setMeasureWithLargestChildEnabled(true);
  TestView a(10, 10);
  TestView b(30, 10);
  row.addView(&a, -1, params(kWrap, kWrap, 1));
  row.addView(&b, -1, params(kWrap, kWrap, 1));
  measureAndLayout(row, kUnspecified, kUnspecified);
  EXPECT_EQ(row.getWidth(), 60);
  EXPECT_EQ(a.getWidth(), 30);
  EXPECT_EQ(b.getWidth(), 30);
}

TEST(LinearLayout, TellsWhenAChildIsTooSmall) {
  Vertical column;
  TestView wide(300, 10);
  column.addView(&wide, -1, params(kWrap, kWrap));
  column.measure(MeasureSpec::atMost(100), kUnspecified);
  EXPECT_EQ(column.getMeasuredState(), 0x01000000);
}

TEST(LinearLayout, MeasuresAgainAfterAChildHasFailed) {
  Vertical column;
  TestView line(5, 10);
  Failing child;
  column.addView(&line, -1, params(kMatch, kWrap));
  column.addView(&child, -1, params(kMatch, kWrap));
  measureAndLayout(column, 100, 100);

  child.failsAt = 1;
  EXPECT_THROW(column.measure(MeasureSpec::exactly(50), MeasureSpec::exactly(100)),
               std::runtime_error);
  // As before, where nothing would be measured if it had not failed.
  measureAndLayout(column, 100, 100);
  EXPECT_EQ(line.getMeasuredWidth(), 100);
  EXPECT_EQ(line.getWidth(), 100);
}

TEST(LinearLayout, LeavesTheParamsAsTheyWereWhenAChildFails) {
  for (const bool vertical : {false, true}) {
    // The second is as large as the layout across it, which measures it again for that.
    for (const bool uniform : {false, true}) {
      LinearLayout layout;
      if (vertical) layout.setOrientation(LinearLayout::Orientation::Vertical);
      Failing child;
      const auto own = uniform ? params(vertical ? kMatch : kWrap, vertical ? kWrap : kMatch)
                               : params(vertical ? kWrap : 0, vertical ? 0 : kWrap, 1);
      const int32_t width = own->width;
      const int32_t height = own->height;
      layout.addView(&child, -1, own);
      child.failsAt = uniform ? 2 : 1;
      EXPECT_THROW(layout.measure(MeasureSpec::atMost(100), MeasureSpec::atMost(100)),
                   std::runtime_error);
      EXPECT_EQ(own->width, width);
      EXPECT_EQ(own->height, height);
    }
  }
}
