#include <gtest/gtest.h>

#include <limits>
#include <memory>
#include <stdexcept>

#include "TestView.h"
#include "hydroid/view/Gravity.h"
#include "hydroid/view/GridLayout.h"
#include "hydroid/view/Space.h"
#include "hydroid/view/ViewStub.h"

using namespace hydroid::view;

namespace {

using Alignment = GridLayout::Alignment;
using Spec = GridLayout::Spec;

constexpr int32_t kUndefined = GridLayout::kUndefined;
constexpr auto kAny = MeasureSpec::unspecified();

std::shared_ptr<GridLayout::LayoutParams> at(const Spec& row, const Spec& column) {
  return std::make_shared<GridLayout::LayoutParams>(row, column);
}

}  // namespace

TEST(GridLayout, FillsItsCellsInOrder) {
  GridLayout grid;
  grid.setColumnCount(2);
  TestView a(10, 10), b(20, 5), c(30, 10);
  for (View* view : {&a, &b, &c}) grid.addView(view);
  // Does not get in the way of finding the cells.
  EXPECT_EQ(grid.getRowCount(), 1);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(grid), (Frame{0, 0, 50, 20}));
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 10, 10}));
  EXPECT_EQ(frameOf(b), (Frame{30, 0, 50, 5}));
  EXPECT_EQ(frameOf(c), (Frame{0, 10, 30, 20}));
  EXPECT_EQ(grid.getRowCount(), 2);
}

TEST(GridLayout, IsMeasuredByTheWeightOfOneThatIsShownAsThatAsks) {
  // Belongs to a platform that does not wait with that.
  class Immediate : public GridLayout {
   public:
    bool isReady = false;

   protected:
    void onRootLayoutRequested() override {
      if (isReady) measure(MeasureSpec::exactly(100), MeasureSpec::exactly(50));
    }
  } grid;
  TestView a(10, 10), b(10, 10);
  // Would get the room that is left if there were no weights.
  grid.addView(&a, -1, at(Spec(0), Spec(1, 1, Alignment::Fill)));
  grid.addView(&b, -1, at(Spec(0), Spec(0, 1, Alignment::Undefined, 1)));
  b.setVisibility(Visibility::Gone);
  measureAndLayout(grid, 100, 50);
  grid.isReady = true;
  b.setVisibility(Visibility::Visible);
  EXPECT_EQ(b.getMeasuredWidth(), 90);
}

TEST(GridLayout, FillsItsCellsFromTopToBottom) {
  GridLayout grid;
  grid.setOrientation(GridLayout::Orientation::Vertical);
  grid.setRowCount(2);
  TestView a(10, 10), b(20, 5), c(30, 10);
  for (View* view : {&a, &b, &c}) grid.addView(view);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(b), (Frame{0, 10, 20, 15}));
  EXPECT_EQ(frameOf(c), (Frame{20, 0, 50, 10}));
}

TEST(GridLayout, GoesAroundCellsThatAreTaken) {
  GridLayout grid;
  grid.setColumnCount(3);
  TestView tall(10, 40), a(10, 10), b(10, 10), c(10, 10);
  grid.addView(&tall, -1, at(Spec(0, 2), Spec(0)));
  for (View* view : {&a, &b, &c}) grid.addView(view);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(a), (Frame{10, 0, 20, 10}));
  EXPECT_EQ(frameOf(b), (Frame{20, 0, 30, 10}));
  // The first row is 10 high, and the second has what is left for the tall one.
  EXPECT_EQ(frameOf(c), (Frame{10, 10, 20, 20}));
  EXPECT_EQ(frameOf(grid), (Frame{0, 0, 30, 40}));
}

TEST(GridLayout, AlignsChildrenInTheirCells) {
  GridLayout grid;
  TestView wide(50, 10);
  TestView end(10, 10), center(10, 10), fill(10, 10), right(10, 10);
  grid.addView(&wide, -1, at(Spec(0), Spec(0)));
  grid.addView(&end, -1, at(Spec(1), Spec(0, 1, Alignment::Trailing)));
  grid.addView(&center, -1, at(Spec(2), Spec(0, 1, Alignment::Center)));
  grid.addView(&fill, -1, at(Spec(3), Spec(0, 1, Alignment::Fill)));
  grid.addView(&right, -1, at(Spec(4), Spec(0, 1, Alignment::Right)));
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(end), (Frame{40, 10, 50, 20}));
  EXPECT_EQ(frameOf(center), (Frame{20, 20, 30, 30}));
  EXPECT_EQ(frameOf(fill), (Frame{0, 30, 50, 40}));
  EXPECT_EQ(frameOf(right), (Frame{40, 40, 50, 50}));

  grid.setLayoutDirection(LayoutDirection::Rtl);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(end), (Frame{0, 10, 10, 20}));
  EXPECT_EQ(frameOf(right), (Frame{40, 40, 50, 50}));
}

TEST(GridLayout, PutsBaselinesOnOneLine) {
  GridLayout grid;
  TestView small(10, 10, 8), large(10, 30, 24);
  grid.addView(&small);
  grid.addView(&large);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(small), (Frame{0, 16, 10, 26}));
  EXPECT_EQ(frameOf(large), (Frame{10, 0, 20, 30}));
}

TEST(GridLayout, SharesOutItsSizeByWeight) {
  GridLayout grid;
  TestView a(10, 10), b(10, 10);
  grid.addView(&a, -1, at(Spec(0), Spec(0, 1, Alignment::Undefined, 1)));
  grid.addView(&b, -1, at(Spec(0), Spec(1, 1, Alignment::Undefined, 3)));
  measureAndLayout(grid, 100, 50);
  // A share each of the 80 that are left.
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 30, 10}));
  EXPECT_EQ(frameOf(b), (Frame{30, 0, 100, 10}));
}

TEST(GridLayout, TakesMarginsForTheOnesThatHaveNone) {
  GridLayout grid;
  grid.setDefaultGap(8);
  grid.setUseDefaultMargins(true);
  TestView a(10, 10), b(10, 10);
  Space space;
  space.setMinimumWidth(5);
  grid.addView(&a);
  grid.addView(&space);
  const auto params = at(Spec(), Spec());
  params->setMargins(1, 2, 3, kUndefined);
  grid.addView(&b, -1, params);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(a), (Frame{4, 4, 14, 14}));
  EXPECT_EQ(frameOf(space), (Frame{18, 0, 23, 0}));
  EXPECT_EQ(frameOf(b), (Frame{24, 2, 34, 12}));
  EXPECT_EQ(frameOf(grid), (Frame{0, 0, 37, 18}));
}

TEST(GridLayout, AlignsBoundsInsteadOfMargins) {
  GridLayout grid;
  grid.setAlignmentMode(GridLayout::AlignmentMode::Bounds);
  TestView a(10, 10), b(10, 10);
  const auto first = at(Spec(0), Spec(0));
  first->setMargins(5, 0, 0, 0);
  grid.addView(&a, -1, first);
  const auto second = at(Spec(1), Spec(0));
  second->setMargins(2, 0, 0, 0);
  grid.addView(&b, -1, second);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(a), (Frame{5, 0, 15, 10}));
  EXPECT_EQ(frameOf(b), (Frame{5, 10, 15, 20}));
}

TEST(GridLayout, LeavesOutThoseThatAreGone) {
  GridLayout grid;
  TestView a(10, 10), b(20, 10);
  grid.addView(&a);
  grid.addView(&b);
  a.setVisibility(Visibility::Gone);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(b), (Frame{0, 0, 20, 10}));
  a.setVisibility(Visibility::Visible);
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(b), (Frame{10, 0, 30, 10}));
}

TEST(GridLayout, FindsParamsThatWereChangedButNotSet) {
  GridLayout grid;
  TestView a(10, 10), b(20, 10);
  const auto params = at(Spec(0), Spec(0));
  grid.addView(&a, -1, params);
  grid.addView(&b, -1, at(Spec(0), Spec(1)));
  measureAndLayout(grid, kAny, kAny);
  params->column = Spec(4);
  grid.requestLayout();
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(b), (Frame{0, 0, 20, 10}));
  EXPECT_EQ(frameOf(a), (Frame{20, 0, 30, 10}));
  EXPECT_EQ(grid.getColumnCount(), 5);
}

TEST(GridLayout, IsNoLargerThanItMayBe) {
  GridLayout grid;
  TestView a(80, 10), b(80, 10);
  grid.addView(&a);
  grid.addView(&b);
  measureAndLayout(grid, MeasureSpec::atMost(100), MeasureSpec::atMost(100));
  EXPECT_EQ(frameOf(grid), (Frame{0, 0, 100, 10}));
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 80, 10}));
}

TEST(GridLayout, WorksWithManyLines) {
  GridLayout grid;
  TestView a(10, 10);
  grid.addView(&a, -1, at(Spec(0), Spec(200000)));
  measureAndLayout(grid, kAny, kAny);
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 10, 10}));
}

TEST(GridLayout, RefusesCellsItCannotHave) {
  EXPECT_THROW(Spec(-1), std::invalid_argument);
  EXPECT_THROW(Spec(0, -1), std::invalid_argument);
  EXPECT_THROW(Spec{std::numeric_limits<int32_t>::max()}, std::invalid_argument);

  GridLayout grid;
  grid.setColumnCount(2);
  TestView a(10, 10);
  EXPECT_THROW(grid.addView(&a, -1, at(Spec(), Spec(2))), std::invalid_argument);
  grid.addView(&a, -1, at(Spec(), Spec(1)));
  EXPECT_THROW(grid.setColumnCount(1), std::invalid_argument);
}

TEST(GridLayout, HasASmallerDefaultGapOnceItIsSet) {
  GridLayout grid;
  TestView child(20, 20);
  grid.setAlignmentMode(GridLayout::AlignmentMode::Bounds);
  grid.setUseDefaultMargins(true);
  grid.setDefaultGap(24);
  grid.addView(&child);
  measureAndLayout(grid, MeasureSpec::atMost(300), MeasureSpec::atMost(300));
  EXPECT_EQ(frameOf(child), (Frame{12, 12, 32, 32}));
  grid.setDefaultGap(8);
  measureAndLayout(grid, MeasureSpec::atMost(300), MeasureSpec::atMost(300));
  EXPECT_EQ(frameOf(child), (Frame{4, 4, 24, 24}));
}

TEST(GridLayout, IsLaidOutByAMeasureThatItsRequestLedTo) {
  // Belongs to a platform that measures as it is asked, and only lays out later.
  class Measuring : public GridLayout {
   public:
    bool isDirect = false;

   protected:
    void onRootLayoutRequested() override {
      if (isDirect) measure(MeasureSpec::exactly(10), kAny);
    }
  };
  Measuring grid;
  TestView child(10, 10);
  grid.addView(&child, -1, at(Spec(0, 1, Alignment::Undefined, 1), Spec(0, 1, Alignment::Leading)));
  measureAndLayout(grid, MeasureSpec::exactly(10), kAny);
  EXPECT_EQ(frameOf(child), (Frame{0, 0, 10, 10}));
  grid.isDirect = true;
  grid.setPadding(20, 0, 0, 0);
  grid.layout(0, 0, 10, 10);
  EXPECT_EQ(frameOf(child), (Frame{20, 0, 30, 10}));
}

TEST(GridLayout, TakesGravitiesForAlignments) {
  GridLayout::LayoutParams params;
  params.setGravity(gravity::kRight | gravity::kCenterVertical);
  EXPECT_EQ(params.column.getAlignment(), Alignment::Right);
  EXPECT_EQ(params.row.getAlignment(), Alignment::Center);
  // As in Android.
  params.setGravity(gravity::kEnd | gravity::kFillVertical);
  EXPECT_EQ(params.column.getAlignment(), Alignment::Right);
  EXPECT_EQ(params.row.getAlignment(), Alignment::Fill);
  params.setGravity(gravity::kBottom);
  EXPECT_EQ(params.column.getAlignment(), Alignment::Undefined);
  EXPECT_EQ(params.row.getAlignment(), Alignment::Trailing);
}

TEST(Space, IsAsSmallAsItCan) {
  Space space;
  space.setMinimumWidth(10);
  EXPECT_EQ(space.getVisibility(), Visibility::Invisible);
  space.measure(MeasureSpec::atMost(100), MeasureSpec::exactly(20));
  EXPECT_EQ(space.getMeasuredWidth(), 10);
  EXPECT_EQ(space.getMeasuredHeight(), 20);
}

TEST(ViewStub, HasNoSize) {
  ViewStub stub;
  stub.setMinimumWidth(10);
  EXPECT_EQ(stub.getVisibility(), Visibility::Gone);
  stub.measure(MeasureSpec::exactly(100), MeasureSpec::exactly(100));
  EXPECT_EQ(stub.getMeasuredWidth(), 0);
}
