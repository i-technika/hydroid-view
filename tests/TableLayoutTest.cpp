#include <gtest/gtest.h>

#include <memory>

#include "TestView.h"
#include "hydroid/view/TableLayout.h"
#include "hydroid/view/TableRow.h"

using namespace hydroid::view;

namespace {

constexpr int32_t kMatch = LayoutParams::kMatchParent;
constexpr int32_t kWrap = LayoutParams::kWrapContent;

std::shared_ptr<TableRow::LayoutParams> cell(int32_t width = kWrap, int32_t height = kWrap) {
  return std::make_shared<TableRow::LayoutParams>(width, height);
}

// Two rows of two cells: 10 and 40 wide, and 30 and 20.
class TableTest : public ::testing::Test {
 protected:
  TableTest() {
    first.addView(&a, -1, cell());
    first.addView(&b, -1, cell());
    second.addView(&c, -1, cell());
    second.addView(&d, -1, cell());
    table.addView(&first);
    table.addView(&second);
  }

  TestView a{10, 10}, b{40, 10}, c{30, 10}, d{20, 20};
  TableRow first, second;
  TableLayout table;
};

}  // namespace

TEST_F(TableTest, HasColumnsAsWideAsTheirLargestCell) {
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(table), (Frame{0, 0, 70, 30}));
  EXPECT_EQ(frameOf(first), (Frame{0, 0, 70, 10}));
  EXPECT_EQ(frameOf(second), (Frame{0, 10, 70, 30}));
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 30, 10}));
  EXPECT_EQ(frameOf(b), (Frame{30, 0, 70, 10}));
  EXPECT_EQ(frameOf(c), (Frame{0, 0, 30, 10}));
  EXPECT_EQ(frameOf(d), (Frame{30, 0, 70, 20}));
}

TEST_F(TableTest, MeasuresAllRowsAgainForOneCell) {
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  c.wantedWidth = 50;
  c.requestLayout();
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 50, 10}));
  EXPECT_EQ(frameOf(b), (Frame{50, 0, 90, 10}));
}

TEST_F(TableTest, ForgetsTheSizesOfAllRowsAfterAMeasureWithNoLayout) {
  c.wantedWidth = 100;
  table.measure(MeasureSpec::unspecified(), MeasureSpec::unspecified());
  EXPECT_EQ(table.getMeasuredWidth(), 140);

  c.wantedWidth = 5;
  c.requestLayout();
  measureAndLayout(table, 50, 50);
  table.measure(MeasureSpec::unspecified(), MeasureSpec::unspecified());
  EXPECT_EQ(table.getMeasuredWidth(), 50);
  EXPECT_EQ(first.getMeasuredWidth(), 50);
}

TEST_F(TableTest, StretchesColumns) {
  table.setColumnStretchable(1, true);
  measureAndLayout(table, 100, 100);
  EXPECT_EQ(frameOf(b), (Frame{30, 0, 100, 10}));
  EXPECT_TRUE(table.isColumnStretchable(1));
  EXPECT_FALSE(table.isColumnStretchable(0));

  table.setStretchAllColumns(true);
  table.requestLayout();
  measureAndLayout(table, 100, 100);
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 45, 10}));
  EXPECT_EQ(frameOf(b), (Frame{45, 0, 100, 10}));
}

TEST_F(TableTest, SharesOutWhatIsForColumnsItDoesNotHave) {
  table.setColumnStretchable(0, true);
  table.setColumnStretchable(5, true);
  measureAndLayout(table, 100, 100);
  // 15 each, and then the 15 of the other one.
  EXPECT_EQ(frameOf(b), (Frame{60, 0, 100, 10}));
}

TEST_F(TableTest, ShrinksColumns) {
  table.setColumnShrinkable(1, true);
  measureAndLayout(table, 50, 100);
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 30, 10}));
  EXPECT_EQ(frameOf(b), (Frame{30, 0, 50, 10}));
}

TEST_F(TableTest, CollapsesColumns) {
  table.setColumnCollapsed(0, true);
  TableRow third;
  TestView e(5, 5);
  third.addView(&e, -1, cell());
  table.addView(&third);
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(a.getVisibility(), Visibility::Gone);
  EXPECT_EQ(e.getVisibility(), Visibility::Gone);
  EXPECT_EQ(frameOf(b), (Frame{0, 0, 40, 10}));

  table.setColumnCollapsed(0, false);
  EXPECT_EQ(a.getVisibility(), Visibility::Visible);
  EXPECT_FALSE(table.isColumnCollapsed(0));
}

TEST_F(TableTest, GivesOtherViewsItsWidth) {
  TestView line(5, 2);
  // As with a width of any kind, which a table does not go by.
  table.addView(&line, -1, std::make_shared<LayoutParams>(7, kWrap));
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(line), (Frame{0, 30, 70, 32}));
}

TEST_F(TableTest, WorksWithNoCellsToStretch) {
  TableLayout empty;
  TableRow row;
  empty.setStretchAllColumns(true);
  empty.addView(&row);
  measureAndLayout(empty, 100, 100);
  EXPECT_EQ(frameOf(row), (Frame{0, 0, 100, 0}));
}

TEST_F(TableTest, HasCellsInColumnsOfTheirOwnAndInMoreThanOne) {
  TableRow third;
  TestView e(5, 5), f(5, 5);
  const auto wide = cell();
  wide->span = 2;
  third.addView(&e, -1, wide);
  const auto last = cell();
  last->column = 3;
  third.addView(&f, -1, last);
  table.addView(&third);
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(e), (Frame{0, 0, 70, 5}));
  // The column between is 0 wide.
  EXPECT_EQ(frameOf(f), (Frame{70, 0, 75, 5}));

  last->column = 2;
  f.setLayoutParams(last);
  EXPECT_EQ(third.getChildCount(), 2);
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(f), (Frame{70, 0, 75, 5}));
}

TEST_F(TableTest, PutsCellsWithAGravityInTheirColumns) {
  const auto params = cell();
  params->gravity = gravity::kEnd;
  a.setLayoutParams(params);
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(a), (Frame{20, 0, 30, 10}));
  EXPECT_EQ(frameOf(b), (Frame{30, 0, 70, 10}));

  params->gravity = gravity::kCenterHorizontal;
  a.setLayoutParams(params);
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(a), (Frame{10, 0, 20, 10}));

  params->gravity = gravity::kStart;
  a.setLayoutParams(params);
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 10, 10}));
}

TEST_F(TableTest, GoesFromRightToLeft) {
  table.setLayoutDirection(LayoutDirection::Rtl);
  measureAndLayout(table, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(frameOf(a), (Frame{40, 0, 70, 10}));
  EXPECT_EQ(frameOf(b), (Frame{0, 0, 40, 10}));
}

TEST(TableRow, IsALinearLayoutInAnotherGroup) {
  TableRow row;
  TestView first(10, 10);
  TestView second(20, 10);
  // Params of another kind, which in Android make the child disappear.
  row.addView(&first, -1, std::make_shared<LayoutParams>(kWrap, kWrap));
  row.addView(&second, -1, std::make_shared<LayoutParams>(kMatch, kWrap));
  measureAndLayout(row, 100, 20);
  EXPECT_EQ(frameOf(first), (Frame{0, 0, 10, 10}));
  EXPECT_EQ(frameOf(second), (Frame{10, 0, 100, 10}));
}
