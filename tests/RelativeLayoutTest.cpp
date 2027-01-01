#include <gtest/gtest.h>

#include <initializer_list>
#include <memory>
#include <stdexcept>
#include <utility>

#include "TestView.h"
#include "hydroid/view/RelativeLayout.h"

using namespace hydroid::view;

namespace {

using Rule = RelativeLayout::Rule;
constexpr int32_t kMatch = LayoutParams::kMatchParent;
constexpr int32_t kWrap = LayoutParams::kWrapContent;
constexpr int32_t kTrue = RelativeLayout::kTrue;

std::shared_ptr<RelativeLayout::LayoutParams> params(
    int32_t width, int32_t height, std::initializer_list<std::pair<Rule, int32_t>> rules = {}) {
  auto result = std::make_shared<RelativeLayout::LayoutParams>(width, height);
  for (const auto& [rule, subject] : rules) result->addRule(rule, subject);
  return result;
}

}  // namespace

TEST(RelativeLayout, IsMeasuredByItsNewRulesAsItAsks) {
  // Belongs to a platform that does not wait with that.
  class Immediate : public RelativeLayout {
   public:
    bool isReady = false;

   protected:
    void onRootLayoutRequested() override {
      if (isReady) measure(MeasureSpec::unspecified(), MeasureSpec::unspecified());
    }
  } layout;
  TestView a(10, 10);
  TestView b(10, 10);
  a.setId(1);
  // Without a rule the last one is measured first.
  const auto lower = params(kWrap, kWrap);
  const auto below = params(kWrap, kWrap);
  layout.addView(&a, -1, lower);
  layout.addView(&b, -1, below);
  measureAndLayout(layout, MeasureSpec::unspecified(), MeasureSpec::unspecified());
  EXPECT_EQ(layout.getMeasuredHeight(), 10);
  layout.isReady = true;
  below->addRule(RelativeLayout::kBelow, 1);
  lower->topMargin = 30;
  layout.requestLayout();
  EXPECT_EQ(layout.getMeasuredHeight(), 50);
}

TEST(RelativeLayout, PlacesChildrenByEachOther) {
  RelativeLayout layout;
  layout.setPadding(1, 2, 3, 4);
  TestView anchor(20, 10);
  TestView after(5, 5);
  TestView between(5, 5);
  anchor.setId(1);
  after.setId(2);
  // Before those it is about.
  const auto betweenParams = params(0, kWrap,
                                    {{RelativeLayout::kRightOf, 1},
                                     {RelativeLayout::kAlignParentRight, kTrue},
                                     {RelativeLayout::kBelow, 2}});
  betweenParams->setMargins(1, 1, 1, 1);
  layout.addView(&between, -1, betweenParams);
  layout.addView(
      &after, -1,
      params(kWrap, kWrap, {{RelativeLayout::kAlignRight, 1}, {RelativeLayout::kBelow, 1}}));
  layout.addView(&anchor);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(anchor), (Frame{1, 2, 21, 12}));
  EXPECT_EQ(frameOf(after), (Frame{16, 12, 21, 17}));
  EXPECT_EQ(frameOf(between), (Frame{22, 18, 96, 23}));
}

TEST(RelativeLayout, PlacesChildrenByItself) {
  RelativeLayout layout;
  TestView corner(10, 10);
  TestView center(20, 10);
  TestView full(1, 1);
  layout.addView(&corner, -1,
                 params(kWrap, kWrap,
                        {{RelativeLayout::kAlignParentRight, kTrue},
                         {RelativeLayout::kAlignParentBottom, kTrue}}));
  layout.addView(&center, -1, params(kWrap, kWrap, {{RelativeLayout::kCenterInParent, kTrue}}));
  layout.addView(&full, -1, params(kMatch, 5));
  measureAndLayout(layout, 100, 50);
  EXPECT_EQ(frameOf(corner), (Frame{90, 40, 100, 50}));
  EXPECT_EQ(frameOf(center), (Frame{40, 20, 60, 30}));
  EXPECT_EQ(frameOf(full), (Frame{0, 0, 100, 5}));
}

TEST(RelativeLayout, WrapsItsChildren) {
  RelativeLayout layout;
  TestView first(30, 10);
  TestView below(10, 10);
  first.setId(1);
  layout.addView(&first);
  layout.addView(&below, -1,
                 params(kWrap, kWrap,
                        {{RelativeLayout::kBelow, 1}, {RelativeLayout::kCenterHorizontal, kTrue}}));
  measureAndLayout(layout, MeasureSpec::atMost(100), MeasureSpec::unspecified());
  EXPECT_EQ(frameOf(layout), (Frame{0, 0, 30, 20}));
  EXPECT_EQ(frameOf(below), (Frame{10, 10, 20, 20}));
}

TEST(RelativeLayout, LooksPastThoseThatAreGone) {
  RelativeLayout layout;
  TestView first(10, 10);
  TestView gone(10, 10);
  TestView last(10, 10);
  TestView alone(10, 10);
  first.setId(1);
  gone.setId(2);
  gone.setVisibility(Visibility::Gone);
  layout.addView(&first);
  layout.addView(&gone, -1, params(kWrap, kWrap, {{RelativeLayout::kRightOf, 1}}));
  layout.addView(&last, -1, params(kWrap, kWrap, {{RelativeLayout::kRightOf, 2}}));
  const auto missing = params(kWrap, kWrap, {{RelativeLayout::kLeftOf, 9}});
  missing->alignWithParent = true;
  layout.addView(&alone, -1, missing);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(last.getLeft(), 10);
  EXPECT_EQ(alone.getRight(), 100);
}

TEST(RelativeLayout, AlignsBaselines) {
  RelativeLayout layout;
  TestView large(10, 40, 30);
  TestView small(10, 10, 8);
  large.setId(1);
  layout.addView(&large);
  layout.addView(&small, -1, params(kWrap, kWrap, {{RelativeLayout::kAlignBaseline, 1}}));
  EXPECT_EQ(layout.getBaseline(), -1);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(small.getTop(), 22);
  EXPECT_EQ(layout.getBaseline(), 30);
  layout.removeView(&large);
  EXPECT_EQ(layout.getBaseline(), -1);
}

TEST(RelativeLayout, StartAndEndFollowTheDirection) {
  RelativeLayout layout;
  layout.setLayoutDirection(LayoutDirection::Rtl);
  TestView first(10, 10);
  TestView second(20, 10);
  first.setId(1);
  layout.addView(&first);
  // The rules about the left go, for those about the start and the end are set.
  const auto next =
      params(kWrap, kWrap, {{RelativeLayout::kEndOf, 1}, {RelativeLayout::kRightOf, 1}});
  layout.addView(&second, -1, next);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(first), (Frame{90, 0, 100, 10}));
  EXPECT_EQ(frameOf(second), (Frame{70, 0, 90, 10}));
  EXPECT_EQ(next->getRule(RelativeLayout::kLeftOf), 1);
  EXPECT_EQ(next->getRule(RelativeLayout::kRightOf), 0);

  layout.requestLayout();
  measureAndLayout(layout, MeasureSpec::unspecified(), MeasureSpec::unspecified());
  EXPECT_EQ(layout.getWidth(), 30);
  EXPECT_EQ(second.getLeft(), 0);

  next->removeRule(RelativeLayout::kEndOf);
  second.setLayoutParams(next);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(second.getRight(), 100);
}

TEST(RelativeLayout, MovesItsContentByTheGravity) {
  RelativeLayout layout;
  TestView first(10, 10);
  TestView second(10, 10);
  first.setId(1);
  second.setId(2);
  layout.addView(&first);
  layout.addView(&second, -1, params(kWrap, kWrap, {{RelativeLayout::kBelow, 1}}));
  layout.setGravity(gravity::kCenter);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(first), (Frame{45, 40, 55, 50}));
  EXPECT_EQ(frameOf(second), (Frame{45, 50, 55, 60}));

  layout.setGravity(gravity::kRight | gravity::kBottom);
  layout.setIgnoreGravity(1);
  layout.requestLayout();
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(first), (Frame{0, 0, 10, 10}));
  EXPECT_EQ(frameOf(second), (Frame{90, 90, 100, 100}));
}

TEST(RelativeLayout, FailsForACircle) {
  RelativeLayout layout;
  TestView a(1, 1);
  TestView b(1, 1);
  auto c = std::make_unique<TestView>(1, 1);
  a.setId(1);
  b.setId(2);
  layout.addView(&a, -1, params(1, 1));
  layout.addView(&b, -1, params(1, 1, {{RelativeLayout::kBelow, 1}}));
  layout.addView(c.get());
  measureAndLayout(layout, 9, 9);
  EXPECT_EQ(b.getTop(), 1);

  c.reset();
  a.setLayoutParams(params(1, 1, {{RelativeLayout::kBelow, 2}}));
  // Each time, and not with what there was before.
  for (int i = 0; i < 2; ++i) {
    EXPECT_THROW(layout.measure(MeasureSpec::exactly(9), MeasureSpec::exactly(9)),
                 std::logic_error);
  }
  a.setLayoutParams(params(1, 1));
  measureAndLayout(layout, 9, 9);
  EXPECT_EQ(b.getTop(), 1);
}
