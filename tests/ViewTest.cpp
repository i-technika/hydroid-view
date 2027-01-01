#include <gtest/gtest.h>

#include <functional>
#include <memory>
#include <stdexcept>
#include <utility>

#include "TestView.h"
#include "hydroid/view/ConstraintLayout.h"
#include "hydroid/view/FrameLayout.h"
#include "hydroid/view/GridLayout.h"
#include "hydroid/view/LinearLayout.h"
#include "hydroid/view/RelativeLayout.h"
#include "hydroid/view/TableRow.h"
#include "hydroid/view/View.h"

using namespace hydroid::view;

namespace {

// Belongs to a platform that measures as it is asked for a layout, or to one that waits with that.
template <typename Layout>
class Immediate : public Layout {
 public:
  explicit Immediate(bool isImmediate) : isImmediate_(isImmediate) {}

 protected:
  void onRootLayoutRequested() override {
    if (isImmediate_) this->measure(MeasureSpec::unspecified(), MeasureSpec::unspecified());
  }

 private:
  bool isImmediate_;
};

template <typename Layout>
class ViewGroupThatIsMeasuredAtOnce : public testing::Test {};
using Layouts = testing::Types<FrameLayout, LinearLayout, RelativeLayout, GridLayout, TableRow,
                               ConstraintLayout>;
// Clang warns of a macro with no names for the types.
TYPED_TEST_SUITE(ViewGroupThatIsMeasuredAtOnce, Layouts, );

class Root : public FrameLayout {
 public:
  int requests = 0;

 protected:
  void onRootLayoutRequested() override { ++requests; }
};

class Forgetful : public View {
 protected:
  void onMeasure(MeasureSpec, MeasureSpec) override {}
};

constexpr auto kUnspecified = MeasureSpec::unspecified();

}  // namespace

TEST(View, TakesItsMinimumSizeOrAllThereIs) {
  View view;
  view.setMinimumWidth(30);
  view.measure(kUnspecified, MeasureSpec::atMost(50));
  EXPECT_EQ(view.getMeasuredWidth(), 30);
  EXPECT_EQ(view.getMeasuredHeight(), 50);
}

TEST(View, MeasuresOnlyForAnotherSpec) {
  TestView view(20, 10);
  view.measure(MeasureSpec::atMost(100), kUnspecified);
  view.layout(0, 0, 20, 10);
  view.measure(MeasureSpec::atMost(100), kUnspecified);
  EXPECT_EQ(view.measureCount, 1);
  // It has this size already.
  view.measure(MeasureSpec::exactly(20), MeasureSpec::exactly(10));
  EXPECT_EQ(view.measureCount, 1);
  view.measure(MeasureSpec::exactly(40), MeasureSpec::exactly(10));
  EXPECT_EQ(view.measureCount, 2);
  view.requestLayout();
  view.measure(MeasureSpec::exactly(40), MeasureSpec::exactly(10));
  EXPECT_EQ(view.measureCount, 3);
}

TEST(View, MeasuresAgainBeforeALayoutWithACachedSize) {
  TestView view(20, 10);
  const auto measure = [&](int32_t width) {
    view.measure(MeasureSpec::atMost(width), kUnspecified);
  };
  measure(100);
  view.layout(0, 0, 20, 10);
  measure(15);
  measure(100);
  EXPECT_EQ(view.measureCount, 2);
  EXPECT_EQ(view.getMeasuredWidth(), 20);
  view.layout(0, 0, 20, 10);
  EXPECT_EQ(view.measureCount, 3);
}

TEST(View, HasTheStatesOfBothSizes) {
  TestView view(20, 10);
  view.measure(MeasureSpec::atMost(5), kUnspecified);
  EXPECT_EQ(view.getMeasuredState(), 0x01000000);
  view.measure(kUnspecified, MeasureSpec::atMost(5));
  EXPECT_EQ(view.getMeasuredState(), 0x00000100);
  EXPECT_EQ(view.getMeasuredHeight(), 5);
}

TEST(View, HasToSetItsMeasuredSize) {
  Forgetful view;
  view.requestLayout();
  EXPECT_THROW(view.measure(kUnspecified, kUnspecified), std::logic_error);
}

TEST(View, AsksTheRootForLayoutOnce) {
  Root root;
  FrameLayout group;
  TestView view(20, 10);
  root.addView(&group);
  group.addView(&view);
  measureAndLayout(root, 100, 100);
  root.requests = 0;

  view.requestLayout();
  view.requestLayout();
  EXPECT_TRUE(group.isLayoutRequested());
  EXPECT_EQ(root.requests, 1);
  measureAndLayout(root, 100, 100);
  EXPECT_FALSE(view.isLayoutRequested());

  view.setVisibility(Visibility::Invisible);
  EXPECT_EQ(root.requests, 1);
  view.setVisibility(Visibility::Gone);
  EXPECT_EQ(root.requests, 2);
}

TEST(View, AsksTheRootAgainAfterAMeasureWithNoLayout) {
  Root root;
  FrameLayout group;
  TestView view(20, 10);
  root.addView(&group);
  group.addView(&view);
  root.requests = 0;
  view.requestLayout();
  EXPECT_EQ(root.requests, 0);

  for (int i = 1; i <= 2; ++i) {
    root.measure(kUnspecified, kUnspecified);
    EXPECT_EQ(root.requests, i - 1);
    view.setMinimumWidth(100 * i);
    view.setMinimumHeight(100 * i);
    EXPECT_EQ(root.requests, i);
  }
  root.measure(kUnspecified, kUnspecified);
  root.layout(0, 0, 100, 100);
  EXPECT_EQ(root.requests, 2);
}

TEST(View, AsksTheRootAgainAfterAMeasureThatHasFailed) {
  class Failing : public View {
   public:
    bool fails = false;

   protected:
    void onMeasure(MeasureSpec, MeasureSpec) override {
      if (fails) throw std::runtime_error("Cannot be measured");
      setMeasuredDimension(20, 10);
    }
  };
  for (const bool hasLayout : {false, true}) {
    Root root;
    FrameLayout group;
    Failing view;
    root.addView(&group);
    group.addView(&view);
    if (hasLayout) measureAndLayout(root, 100, 100);

    view.fails = true;
    root.requests = 0;
    EXPECT_THROW(root.measure(MeasureSpec::exactly(50), MeasureSpec::exactly(50)),
                 std::runtime_error);
    EXPECT_EQ(root.requests, 0);
    view.fails = false;
    view.requestLayout();
    EXPECT_EQ(root.requests, 1);
    view.requestLayout();
    EXPECT_EQ(root.requests, 1);
  }
}

TEST(View, ForgetsTheSizesFromBeforeAChangeAfterAMeasureWithNoLayout) {
  Root root;
  FrameLayout groups[2];
  TestView views[] = {{20, 10}, {20, 10}};
  for (size_t i = 0; i < 2; ++i) {
    groups[i].addView(&views[i]);
    root.addView(&groups[i], -1, std::make_shared<FrameLayout::LayoutParams>(-2, -2));
    views[i].setLayoutParams(std::make_shared<FrameLayout::LayoutParams>(-2, -2));
  }
  root.measure(kUnspecified, kUnspecified);
  EXPECT_EQ(root.getMeasuredHeight(), 10);

  // The second one is requested with no measure since the first.
  for (TestView& view : views) {
    view.wantedHeight = 100;
    view.requestLayout();
  }
  measureAndLayout(root, 50, 50);
  root.measure(kUnspecified, kUnspecified);
  EXPECT_EQ(root.getMeasuredHeight(), 100);
  for (const FrameLayout& group : groups) EXPECT_EQ(group.getMeasuredHeight(), 100);
}

TEST(View, ForgetsTheSizesOfEachMeasureWithNoLayout) {
  const auto measureFor = [](View& root, int32_t size) {
    root.measure(MeasureSpec::atMost(size), MeasureSpec::atMost(size));
  };
  for (const bool measuresBetween : {false, true}) {
    SCOPED_TRACE(measuresBetween);
    TestView first(10, 10), second(10, 10);
    FrameLayout group;
    group.addView(&first);
    group.addView(&second);
    Root root;
    root.addView(
        &group, -1,
        std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent));
    for (int i = 0; i < 2; ++i) measureAndLayout(root, 100, 100);

    first.requestLayout();
    measureFor(root, 200);
    first.wantedWidth = 50;
    first.requestLayout();
    if (measuresBetween) measureFor(root, 200);
    second.wantedWidth = 60;
    second.requestLayout();
    measureAndLayout(root, 100, 100);
    measureFor(root, 200);
    EXPECT_EQ(group.getMeasuredWidth(), 60);
    EXPECT_EQ(root.getMeasuredWidth(), 60);
  }
}

// The card has no request of its own as one that is gone in it does, and is measured twice.
TEST(View, KeepsTheSizesOfAParentWithNoRequest) {
  const auto params = [](int32_t width, int32_t height) {
    return std::make_shared<LayoutParams>(width, height);
  };
  constexpr int32_t kMatch = LayoutParams::kMatchParent;
  constexpr int32_t kWrap = LayoutParams::kWrapContent;
  TestView text(20, 10), bar(4, 0), hidden(5, 5), other(20, 10);
  FrameLayout gone, card;
  gone.addView(&hidden);
  gone.setVisibility(Visibility::Gone);
  card.addView(&text, -1, params(kWrap, kWrap));
  card.addView(&bar, -1, params(4, kMatch));
  card.addView(&gone, -1, params(kWrap, kWrap));
  LinearLayout row;
  row.addView(&card, -1, params(kWrap, kMatch));
  row.addView(&other, -1, params(kWrap, kWrap));
  const auto layOut = [&] {
    measureAndLayout(row, MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  };
  for (int i = 0; i < 2; ++i) layOut();
  ASSERT_EQ(bar.getHeight(), 10);
  hidden.requestLayout();
  layOut();
  EXPECT_EQ(bar.getHeight(), 10);
  other.requestLayout();
  layOut();
  EXPECT_EQ(bar.getHeight(), 10);
}

TEST(View, KeepsTheSizesOfAParentWithNoRequestAfterAMeasure) {
  const auto params = [](int32_t width, int32_t height) {
    return std::make_shared<LayoutParams>(width, height);
  };
  constexpr int32_t kMatch = LayoutParams::kMatchParent;
  constexpr int32_t kWrap = LayoutParams::kWrapContent;
  TestView line(20, 10), hidden(20, 10), text(21, 10);
  FrameLayout gone, group;
  gone.addView(&hidden, -1, params(kWrap, kWrap));
  gone.setVisibility(Visibility::Gone);
  group.addView(&line, -1, params(kMatch, kWrap));
  group.addView(&gone, -1, params(kWrap, kWrap));
  group.addView(&text, -1, params(kWrap, kWrap));
  LinearLayout column;
  column.setOrientation(LinearLayout::Orientation::Vertical);
  column.addView(&group, -1, params(kMatch, kWrap));
  Root root;
  root.addView(&column, -1, params(kWrap, kWrap));
  measureAndLayout(root, 300, 300);
  ASSERT_EQ(line.getWidth(), 21);
  root.measure(MeasureSpec::exactly(100), MeasureSpec::exactly(60));
  hidden.requestLayout();
  measureAndLayout(root, 300, 300);
  EXPECT_EQ(line.getWidth(), 21);
}

TEST(View, DoesNotAskTheRootAgainDuringItsMeasureOrLayout) {
  class Asking : public View {
   protected:
    void onMeasure(MeasureSpec, MeasureSpec) override {
      requestLayout();
      setMeasuredDimension(20, 10);
    }
    void onLayout(bool, Int, Int, Int, Int) override { requestLayout(); }
  };
  Root root;
  Asking view;
  root.addView(&view);
  root.requests = 0;
  root.measure(kUnspecified, kUnspecified);
  root.measure(MeasureSpec::exactly(50), MeasureSpec::exactly(50));
  root.layout(0, 0, 50, 50);
  EXPECT_EQ(root.requests, 0);
}

TEST(View, PaddingFollowsTheDirection) {
  View view;
  view.setPaddingRelative(1, 2, 3, 4);
  EXPECT_EQ(view.getPaddingLeft(), 1);
  view.setLayoutDirection(LayoutDirection::Rtl);
  EXPECT_EQ(view.getPaddingLeft(), 3);
  EXPECT_EQ(view.getPaddingRight(), 1);
  EXPECT_EQ(view.getPaddingStart(), 1);
  view.setPadding(5, 6, 7, 8);
  EXPECT_EQ(view.getPaddingLeft(), 5);
  EXPECT_EQ(view.getPaddingStart(), 7);
}

TEST(View, InheritsTheDirection) {
  FrameLayout root;
  FrameLayout group;
  View inherits;
  View leftToRight;
  leftToRight.setLayoutDirection(LayoutDirection::Ltr);
  root.addView(&group);
  group.addView(&inherits);
  group.addView(&leftToRight);
  // Before the direction is known, which must not keep the padding from following it.
  inherits.setPaddingRelative(1, 0, 3, 0);
  EXPECT_EQ(inherits.getPaddingLeft(), 1);

  root.setInheritedLayoutDirection(LayoutDirection::Rtl);
  measureAndLayout(root, 100, 100);
  EXPECT_TRUE(inherits.isLayoutRtl());
  EXPECT_EQ(inherits.getPaddingLeft(), 3);
  EXPECT_FALSE(leftToRight.isLayoutRtl());

  root.setLayoutDirection(LayoutDirection::Ltr);
  EXPECT_FALSE(inherits.isLayoutRtl());
  EXPECT_EQ(inherits.getPaddingLeft(), 1);
}

TEST(View, MovesWhatIsInItForAnotherDirectionOfThePlatform) {
  FrameLayout root;
  FrameLayout group;
  FrameLayout inner;
  TestView child(20, 10);
  root.addView(&group);
  group.addView(&inner);
  inner.addView(&child, -1, std::make_shared<LayoutParams>(20, 10));
  measureAndLayout(root, 100, 100);
  EXPECT_EQ(child.getLeft(), 0);
  for (const auto& [direction, left] :
       {std::pair{LayoutDirection::Rtl, 80}, std::pair{LayoutDirection::Ltr, 0}}) {
    root.setInheritedLayoutDirection(direction);
    measureAndLayout(root, 100, 100);
    EXPECT_EQ(child.getLeft(), left);
  }
}

TEST(View, MovesWhatIsInItOnceItLeavesAGroupOfAnotherDirection) {
  FrameLayout outer;
  outer.setLayoutDirection(LayoutDirection::Rtl);
  FrameLayout group;
  FrameLayout inner;
  TestView child(20, 10);
  inner.addView(&child, -1, std::make_shared<LayoutParams>(20, 10));
  group.addView(&inner);
  outer.addView(&group);
  measureAndLayout(outer, 100, 100);
  ASSERT_EQ(child.getLeft(), 80);
  outer.removeView(&group);
  group.setInheritedLayoutDirection(LayoutDirection::Ltr);
  measureAndLayout(group, 100, 100);
  EXPECT_FALSE(inner.isLayoutRtl());
  EXPECT_EQ(child.getLeft(), 0);
}

TEST(View, MovesWhatIsInItWhenMeasuredBeforeItIsToldItsDirection) {
  for (const bool isTold : {true, false}) {
    SCOPED_TRACE(isTold ? "told after it" : "never told");
    FrameLayout outer;
    outer.setLayoutDirection(LayoutDirection::Rtl);
    FrameLayout group;
    FrameLayout inner;
    TestView child(20, 10);
    inner.addView(&child, -1, std::make_shared<LayoutParams>(20, 10));
    group.addView(&inner);
    outer.addView(&group);
    measureAndLayout(outer, 100, 100);
    ASSERT_EQ(child.getLeft(), 80);
    outer.removeView(&group);
    group.requestLayout();
    measureAndLayout(group, 100, 100);
    if (isTold) group.setInheritedLayoutDirection(LayoutDirection::Ltr);
    measureAndLayout(group, 100, 100);
    EXPECT_FALSE(inner.isLayoutRtl());
    EXPECT_EQ(child.getLeft(), 0);
  }
}

// Gives its children places without measuring them, and may fail in that.
class PlacingGroup : public ViewGroup {
 public:
  int32_t childWidth = 10;
  bool failsSize = false;
  bool failsFrame = false;
  bool failsLayout = false;

 protected:
  void onSizeChanged(Int, Int, Int, Int) override {
    if (std::exchange(failsSize, false)) throw std::runtime_error("Cannot have the size");
  }
  void onFrameChanged() override {
    if (std::exchange(failsFrame, false)) throw std::runtime_error("Cannot have the frame");
  }
  void onLayout(bool, Int, Int, Int, Int) override {
    if (std::exchange(failsLayout, false)) throw std::runtime_error("Cannot be laid out");
    for (int32_t i = 0; i < getChildCount(); ++i) getChildAt(i)->layout(0, 0, childWidth, 10);
  }
};

TEST(View, IsLaidOutAgainInTheSameFrameAfterItThrew) {
  for (const auto fails :
       {&PlacingGroup::failsSize, &PlacingGroup::failsFrame, &PlacingGroup::failsLayout}) {
    PlacingGroup root;
    PlacingGroup group;
    SCOPED_TRACE(fails == &PlacingGroup::failsSize    ? "onSizeChanged"
                 : fails == &PlacingGroup::failsFrame ? "onFrameChanged"
                                                      : "onLayout");
    TestView child(20, 10);
    group.addView(&child);
    root.addView(&group);
    measureAndLayout(root, 100, 100);
    ASSERT_EQ(child.getWidth(), 10);
    root.childWidth = 50;
    group.childWidth = 50;
    group.*fails = true;
    root.requestLayout();
    EXPECT_THROW(measureAndLayout(root, 100, 100), std::runtime_error);
    root.requestLayout();
    measureAndLayout(root, 100, 100);
    EXPECT_EQ(group.getWidth(), 50);
    EXPECT_EQ(child.getWidth(), 50);
  }
}

TEST(View, HasTheDirectionOfTheParentOnceItIsAdded) {
  FrameLayout root;
  root.setLayoutDirection(LayoutDirection::Rtl);
  FrameLayout group;
  View child;
  group.addView(&child);
  EXPECT_FALSE(child.isLayoutRtl());
  // Without being measured, which a view that is gone is not.
  const auto params = std::make_shared<FrameLayout::LayoutParams>(1, 1);
  params->setMarginStart(5);
  root.addView(&group, -1, params);
  EXPECT_TRUE(group.isLayoutRtl());
  EXPECT_TRUE(child.isLayoutRtl());
  EXPECT_EQ(params->rightMargin, 5);
  EXPECT_EQ(params->leftMargin, 0);
}

TEST(View, HasTheDirectionOfTheLocale) {
  View view;
  View::setLocaleLayoutDirection(LayoutDirection::Rtl);
  view.setLayoutDirection(LayoutDirection::Locale);
  View::setLocaleLayoutDirection(LayoutDirection::Ltr);
  EXPECT_TRUE(view.isLayoutRtl());
}

TEST(ViewGroup, HasTheSpecsOfAndroidForAChild) {
  const auto spec = [](MeasureSpec parent, int32_t dimension) {
    return ViewGroup::getChildMeasureSpec(parent, 10, dimension);
  };
  constexpr int32_t kMatch = LayoutParams::kMatchParent;
  constexpr int32_t kWrap = LayoutParams::kWrapContent;
  EXPECT_EQ(spec(MeasureSpec::exactly(100), 200), MeasureSpec::exactly(200));
  EXPECT_EQ(spec(MeasureSpec::exactly(100), kMatch), MeasureSpec::exactly(90));
  EXPECT_EQ(spec(MeasureSpec::exactly(100), kWrap), MeasureSpec::atMost(90));
  EXPECT_EQ(spec(MeasureSpec::atMost(100), kMatch), MeasureSpec::atMost(90));
  EXPECT_EQ(spec(MeasureSpec::atMost(100), kWrap), MeasureSpec::atMost(90));
  EXPECT_EQ(spec(MeasureSpec::unspecified(100), 200), MeasureSpec::exactly(200));
  EXPECT_EQ(spec(MeasureSpec::unspecified(100), kMatch), MeasureSpec::unspecified(90));
  EXPECT_EQ(spec(MeasureSpec::unspecified(100), kWrap), MeasureSpec::unspecified(90));
  EXPECT_EQ(spec(MeasureSpec::exactly(5), kMatch), MeasureSpec::exactly(0));
}

TEST(ViewGroup, KeepsTheTreeRight) {
  auto group = std::make_unique<FrameLayout>();
  FrameLayout other;
  View first;
  auto second = std::make_unique<View>();
  group->addView(&first);
  group->addView(second.get(), 0);
  EXPECT_EQ(group->indexOfChild(&first), 1);
  EXPECT_THROW(other.addView(&first), std::logic_error);
  EXPECT_THROW(other.addView(nullptr), std::invalid_argument);

  second.reset();
  EXPECT_EQ(group->getChildCount(), 1);
  EXPECT_EQ(group->getChildAt(0), &first);
  EXPECT_EQ(group->getChildAt(1), nullptr);

  View third;
  EXPECT_THROW(group->addView(&third, 2), std::out_of_range);
  EXPECT_EQ(third.getParent(), nullptr);

  group->removeView(&first);
  EXPECT_EQ(first.getParent(), nullptr);
  other.addView(&first);

  group->addView(&third);
  group.reset();
  EXPECT_EQ(third.getParent(), nullptr);
}

TEST(ViewGroup, FailsForAViewItIsIn) {
  FrameLayout outer;
  FrameLayout middle;
  FrameLayout inner;
  outer.addView(&middle);
  middle.addView(&inner);
  EXPECT_THROW(outer.addView(&outer), std::logic_error);
  EXPECT_THROW(inner.addView(&outer), std::logic_error);
  EXPECT_EQ(inner.getChildCount(), 0);
  EXPECT_EQ(outer.getParent(), nullptr);
}

TYPED_TEST(ViewGroupThatIsMeasuredAtOnce, HasTheChildrenItGets) {
  constexpr auto any = MeasureSpec::unspecified();
  Immediate<TypeParam> atOnce(true);
  Immediate<TypeParam> later(false);
  TestView first(30, 20), second(50, 40);
  TestView firstLater(30, 20), secondLater(50, 40);
  atOnce.addView(&first);
  later.addView(&firstLater);
  measureAndLayout(atOnce, any, any);
  measureAndLayout(later, any, any);
  atOnce.addView(&second);
  later.addView(&secondLater);
  later.measure(any, any);
  EXPECT_EQ(atOnce.getMeasuredWidth(), later.getMeasuredWidth());
  EXPECT_EQ(atOnce.getMeasuredHeight(), 40);
  measureAndLayout(atOnce, any, any);
  measureAndLayout(later, any, any);
  EXPECT_EQ(frameOf(second), frameOf(secondLater));
  EXPECT_EQ(second.getWidth(), 50);
}

// Belongs to a platform that measures and lays out as it is asked, or to one that waits with that.
class Direct : public FrameLayout {
 public:
  bool isDirect = false;
  int requests = 0;

 protected:
  void onRootLayoutRequested() override {
    ++requests;
    if (isDirect) measureAndLayout(*this, 100, 50);
  }
};

// A row as large as its params say, with a view that has a margin at its start.
class RowWithMargin {
 public:
  LinearLayout row;
  TestView view{10, 10};

  RowWithMargin() {
    const auto params = std::make_shared<LinearLayout::LayoutParams>(10, 10);
    params->setMarginStart(20);
    row.addView(&view, -1, params);
  }

  static std::shared_ptr<FrameLayout::LayoutParams> size() {
    return std::make_shared<FrameLayout::LayoutParams>(60, 20);
  }
};

TEST(View, IsLaidOutOnceWithItsNewDirectionInAll) {
  for (const bool isInherited : {false, true}) {
    for (const bool isDirect : {false, true}) {
      Direct root;
      RowWithMargin inner;
      root.addView(&inner.row, -1, RowWithMargin::size());
      measureAndLayout(root, 100, 50);
      EXPECT_EQ(frameOf(inner.view), (Frame{20, 0, 30, 10}));
      root.requests = 0;
      root.isDirect = isDirect;
      if (isInherited) {
        root.setInheritedLayoutDirection(LayoutDirection::Rtl);
      } else {
        root.setLayoutDirection(LayoutDirection::Rtl);
      }
      EXPECT_EQ(root.requests, 1);
      measureAndLayout(root, 100, 50);
      EXPECT_EQ(frameOf(inner.view), (Frame{30, 0, 40, 10}));
    }
  }
}

TEST(ViewGroup, LaysOutAChildWithTheDirectionItGetsInAll) {
  for (const bool isDirect : {false, true}) {
    Direct root;
    root.setLayoutDirection(LayoutDirection::Rtl);
    LinearLayout group;
    RowWithMargin inner;
    group.addView(&inner.row, -1, std::make_shared<LinearLayout::LayoutParams>(60, 20));
    measureAndLayout(group, 60, 20);
    EXPECT_EQ(frameOf(inner.view), (Frame{20, 0, 30, 10}));
    measureAndLayout(root, 100, 50);
    root.isDirect = isDirect;
    root.addView(&group, -1, RowWithMargin::size());
    measureAndLayout(root, 100, 50);
    EXPECT_EQ(frameOf(inner.view), (Frame{30, 0, 40, 10}));
  }
}

// Does something once as it gets its direction.
class Turning : public TestView {
 public:
  using TestView::TestView;
  std::function<void()> action;

 protected:
  void onRtlPropertiesChanged(LayoutDirection) override {
    if (action) std::exchange(action, nullptr)();
  }
};

TEST(View, TellsThePlatformOfADirectionThatHasFailed) {
  Direct root;
  RowWithMargin inner;
  Turning turning(10, 10);
  root.addView(&inner.row, -1, RowWithMargin::size());
  root.addView(&turning);
  measureAndLayout(root, 100, 50);
  root.requests = 0;
  turning.action = [] { throw std::runtime_error("It fails"); };
  EXPECT_THROW(root.setLayoutDirection(LayoutDirection::Rtl), std::runtime_error);
  EXPECT_EQ(root.requests, 1);
  measureAndLayout(root, 100, 50);
  EXPECT_EQ(frameOf(inner.row), (Frame{40, 0, 100, 20}));
  EXPECT_EQ(frameOf(inner.view), (Frame{30, 0, 40, 10}));
  root.requestLayout();
  EXPECT_EQ(root.requests, 2);
}

TEST(View, MayLeaveARootThatEndsAsItGetsItsDirection) {
  auto root = std::make_unique<Direct>();
  Turning turning(10, 10);
  root->addView(&turning);
  measureAndLayout(*root, 100, 50);
  turning.action = [&] {
    root->removeView(&turning);
    root.reset();
  };
  turning.rootRequests = 0;
  turning.setLayoutDirection(LayoutDirection::Rtl);
  EXPECT_FALSE(root);
  EXPECT_EQ(turning.getLayoutDirection(), LayoutDirection::Rtl);
  EXPECT_GT(turning.rootRequests, 0);
}

TEST(View, IsNoRootThatAsksOnceItHasAParent) {
  // Belongs to a platform that is only to hear of roots.
  class Root : public Direct {
   public:
    bool hadParent = false;

   protected:
    void onRootLayoutRequested() override {
      Direct::onRootLayoutRequested();
      if (getParent()) hadParent = true;
    }
  };
  Direct outer;
  Root root;
  Turning turning(10, 10);
  root.setPaddingRelative(5, 0, 0, 0);
  root.addView(&turning);
  measureAndLayout(root, 100, 50);
  measureAndLayout(outer, 100, 50);
  outer.requests = 0;
  turning.action = [&] { outer.addView(&root); };
  root.setLayoutDirection(LayoutDirection::Rtl);
  EXPECT_EQ(root.getParent(), &outer);
  EXPECT_FALSE(root.hadParent);
  EXPECT_GT(outer.requests, 0);
}

TEST(ViewGroup, FailsForNoParams) {
  class Picky : public FrameLayout {
   protected:
    bool checkLayoutParams(const hydroid::view::LayoutParams&) const override { return false; }
    std::shared_ptr<hydroid::view::LayoutParams> generateLayoutParams(
        const std::shared_ptr<hydroid::view::LayoutParams>&) override {
      return nullptr;
    }
  };
  Picky group;
  View child;
  EXPECT_THROW(group.addView(&child), std::invalid_argument);
  EXPECT_EQ(group.getChildCount(), 0);
  EXPECT_EQ(child.getParent(), nullptr);
}

TEST(ViewGroup, AsksOnlyTheRootForALayoutAsAChildIsAdded) {
  Root root;
  measureAndLayout(root, 100, 100);
  root.requests = 0;
  TestView child(20, 10);
  measureAndLayout(child, 20, 10);
  child.rootRequests = 0;
  root.addView(&child, -1, std::make_shared<LayoutParams>(20, 10));
  EXPECT_GE(root.requests, 1);
  EXPECT_EQ(child.rootRequests, 0);
  EXPECT_TRUE(child.isLayoutRequested());
}

TEST(ViewGroup, MakesParamsIntoItsOwn) {
  FrameLayout group;
  View view;
  auto margins = std::make_shared<MarginLayoutParams>(7, 8);
  margins->setMargins(1, 2, 3, 4);
  view.setLayoutParams(margins);
  group.addView(&view);
  const auto* params = dynamic_cast<FrameLayout::LayoutParams*>(view.getLayoutParams().get());
  ASSERT_NE(params, nullptr);
  EXPECT_EQ(params->width, 7);
  EXPECT_EQ(params->bottomMargin, 4);
  EXPECT_EQ(params->gravity, FrameLayout::LayoutParams::kUnspecifiedGravity);
  // Android fails at the next layout.
  EXPECT_THROW(view.setLayoutParams(margins), std::invalid_argument);
}
