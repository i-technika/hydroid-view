#include <gtest/gtest.h>

#include <functional>
#include <initializer_list>
#include <memory>
#include <optional>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include "TestView.h"
#include "hydroid/view/Barrier.h"
#include "hydroid/view/ConstraintHelper.h"
#include "hydroid/view/ConstraintLayout.h"
#include "hydroid/view/Flow.h"
#include "hydroid/view/FrameLayout.h"
#include "hydroid/view/Guideline.h"
#include "hydroid/view/Placeholder.h"

using namespace hydroid::view;

namespace {

using Params = ConstraintLayout::LayoutParams;
constexpr int32_t kWrap = LayoutParams::kWrapContent;
constexpr int32_t kMatch = LayoutParams::kMatchParent;
constexpr int32_t kParent = Params::kParentId;

std::shared_ptr<Params> params(int32_t width, int32_t height,
                               const std::function<void(Params&)>& setUp = {}) {
  auto result = std::make_shared<Params>(width, height);
  if (setUp) setUp(*result);
  return result;
}

void add(ConstraintLayout& layout, View& child, int32_t id, std::shared_ptr<Params> with) {
  child.setId(id);
  layout.addView(&child, -1, std::move(with));
}

void atTopLeft(Params& p) {
  p.leftToLeft = kParent;
  p.topToTop = kParent;
}

void atTopStart(Params& p) {
  p.startToStart = kParent;
  p.topToTop = kParent;
}

}  // namespace

TEST(ConstraintLayout, PlacesChildrenByTheirConnections) {
  ConstraintLayout layout;
  layout.setPadding(10, 11, 12, 13);
  TestView a(20, 10);
  TestView b(30, 10);
  TestView all(1, 1);
  // Before the one it is connected to.
  add(layout, b, 2, params(Params::kMatchConstraint, kWrap, [](Params& p) {
        p.leftToRight = 1;
        p.rightToRight = kParent;
        p.topToBottom = 1;
        p.rightMargin = 3;
      }));
  add(layout, a, 1, params(kWrap, kWrap, [](Params& p) {
        atTopLeft(p);
        p.setMargins(5, 6, 0, 0);
      }));
  add(layout, all, 3, params(kMatch, kMatch, [](Params& p) { p.setMargins(1, 2, 3, 4); }));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(a), (Frame{15, 17, 35, 27}));
  EXPECT_EQ(frameOf(b), (Frame{35, 27, 85, 37}));
  EXPECT_EQ(frameOf(all), (Frame{11, 13, 85, 83}));
}

TEST(ConstraintLayout, WrapsItsChildren) {
  ConstraintLayout layout;
  layout.setPadding(1, 2, 3, 4);
  TestView child(30, 20);
  add(layout, child, 1, params(kWrap, kWrap, atTopLeft));
  const auto atMost = MeasureSpec::atMost(200);
  layout.measure(atMost, atMost);
  EXPECT_EQ(layout.getMeasuredWidth(), 34);
  EXPECT_EQ(layout.getMeasuredHeight(), 26);
  layout.setMinWidth(50);
  layout.setMaxHeight(10);
  layout.measure(atMost, atMost);
  EXPECT_EQ(layout.getMeasuredWidth(), 50);
  EXPECT_EQ(layout.getMeasuredHeight(), 10);
}

TEST(ConstraintLayout, HasTheMinimumSizeWithNoChildren) {
  ConstraintLayout layout;
  layout.setMinWidth(50);
  layout.measure(MeasureSpec::atMost(200), MeasureSpec::unspecified(0));
  EXPECT_EQ(layout.getMeasuredWidth(), 50);
  EXPECT_EQ(layout.getMeasuredHeight(), 0);
}

TEST(ConstraintLayout, LimitsAWrappedSizeWhereAskedTo) {
  ConstraintLayout layout;
  TestView wide(200, 10);
  TestView limited(200, 10);
  TestView narrow(30, 10);
  Guideline edge;
  add(layout, edge, 4, params(kWrap, kWrap, [](Params& p) {
        p.orientation = ConstraintLayout::LayoutParams::kVertical;
        p.guideBegin = 60;
      }));
  const auto between = [](Params& p) {
    p.leftToLeft = kParent;
    p.rightToLeft = 4;
    p.topToTop = kParent;
  };
  add(layout, wide, 1, params(kWrap, kWrap, between));
  add(layout, limited, 2, params(kWrap, kWrap, [&](Params& p) {
        between(p);
        p.constrainedWidth = true;
      }));
  add(layout, narrow, 3, params(Params::kMatchConstraint, kWrap, [&](Params& p) {
        between(p);
        p.matchConstraintDefaultWidth = ConstraintLayout::MatchConstraint::Wrap;
      }));
  measureAndLayout(layout, 100, 100);
  // Only the layout limits it, not what it is connected to.
  EXPECT_GT(wide.getWidth(), 60);
  EXPECT_EQ(frameOf(limited), (Frame{0, 0, 60, 10}));
  EXPECT_EQ(frameOf(narrow), (Frame{15, 0, 45, 10}));
}

TEST(ConstraintLayout, AlignsBaselines) {
  ConstraintLayout layout;
  TestView a(10, 20, 15);
  TestView b(10, 10, 4);
  add(layout, a, 1, params(kWrap, kWrap, atTopLeft));
  add(layout, b, 2, params(kWrap, kWrap, [](Params& p) {
        p.leftToRight = 1;
        p.baselineToBaseline = 1;
      }));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(b), (Frame{10, 11, 20, 21}));
}

TEST(ConstraintLayout, AlignsABaselineWithItselfByItsOwnId) {
  for (const bool nested : {false, true}) {
    ConstraintLayout outer;
    ConstraintLayout layout;
    TestView view(10, 20, 15);
    add(layout, view, 1, params(kWrap, kWrap, [](Params& p) {
          p.leftToLeft = kParent;
          p.baselineToBottom = 5;
        }));
    layout.setId(5);
    if (nested) {
      outer.addView(&layout, -1, params(100, 100, atTopLeft));
      measureAndLayout(outer, 100, 100);
    } else {
      measureAndLayout(layout, 100, 100);
    }
    // Only one with the params of another ConstraintLayout.
    EXPECT_EQ(frameOf(view), (nested ? Frame{0, 85, 10, 105} : Frame{0, 0, 10, 20}));
  }
}

TEST(ConstraintLayout, KeepsTheMarginsOfAViewThatIsAddedAgain) {
  ConstraintLayout layout;
  layout.setLayoutDirection(LayoutDirection::Rtl);
  TestView view(20, 10);
  add(layout, view, 1, params(kWrap, kWrap));
  // Now that the view has its direction. The start is on the right, and so leaves the left one.
  const auto own = params(kWrap, kWrap, atTopLeft);
  own->leftMargin = 17;
  own->setMarginStart(1);
  view.setLayoutParams(own);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(view.getLeft(), 17);

  layout.removeView(&view);
  layout.addView(&view);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(view.getLeft(), 17);
}

TEST(ConstraintLayout, KeepsTheMarginsOfAViewInOneThatIsAddedAgain) {
  ConstraintLayout layout;
  layout.setLayoutDirection(LayoutDirection::Rtl);
  ConstraintLayout inner;
  add(layout, inner, 1, params(100, 100, atTopLeft));
  TestView view(20, 10);
  add(inner, view, 2, params(kWrap, kWrap, atTopLeft));
  measureAndLayout(layout, 100, 100);

  layout.removeView(&inner);
  EXPECT_TRUE(view.isLayoutRtl());
  const auto own = params(kWrap, kWrap, atTopLeft);
  own->leftMargin = 17;
  own->setMarginStart(1);
  view.setLayoutParams(own);
  layout.addView(&inner);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(view.getLeft(), 17);
}

TEST(ConstraintLayout, MirrorsWhatIsRelative) {
  ConstraintLayout layout;
  TestView biased(20, 10);
  TestView left(20, 10);
  TestView byLine(20, 10);
  Guideline line;
  add(layout, biased, 1, params(kWrap, kWrap, [](Params& p) {
        atTopStart(p);
        p.endToEnd = kParent;
        p.horizontalBias = 0.25f;
      }));
  add(layout, left, 2, params(kWrap, kWrap, atTopLeft));
  add(layout, line, 3, params(kWrap, kWrap, [](Params& p) {
        p.orientation = Params::kVertical;
        p.guidePercent = 0.2f;
      }));
  add(layout, byLine, 4, params(kWrap, kWrap, [](Params& p) {
        p.startToStart = 3;
        p.topToTop = kParent;
        p.setMarginStart(5);
      }));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(biased.getLeft(), 20);
  EXPECT_EQ(left.getLeft(), 0);
  EXPECT_EQ(line.getLeft(), 20);
  EXPECT_EQ(byLine.getLeft(), 25);
  // Though no child asks for a layout.
  layout.setLayoutDirection(LayoutDirection::Rtl);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(biased.getLeft(), 60);
  EXPECT_EQ(left.getLeft(), 0);
  EXPECT_EQ(line.getLeft(), 80);
  EXPECT_EQ(byLine.getLeft(), 55);
}

TEST(ConstraintLayout, MovesItsGuidelines) {
  ConstraintLayout layout;
  TestView child(20, 10);
  Guideline line;
  EXPECT_THROW(line.setGuidelineBegin(1), std::logic_error);
  add(layout, line, 1, params(kWrap, kWrap, [](Params& p) {
        p.orientation = Params::kHorizontal;
        p.guideBegin = 30;
      }));
  add(layout, child, 2, params(kWrap, kWrap, [](Params& p) { p.topToTop = 1; }));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(child.getTop(), 30);
  line.setGuidelineBegin(40);
  EXPECT_TRUE(layout.isLayoutRequested());
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(child.getTop(), 40);
  line.setGuidelinePercent(0.5f);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(child.getTop(), 50);
  line.setVisibility(Visibility::Visible);
  EXPECT_EQ(line.getVisibility(), Visibility::Gone);
}

TEST(ConstraintLayout, ConnectsAChildToAGuidelineAfterIt) {
  ConstraintLayout layout;
  TestView child(20, 10);
  Guideline line;
  add(layout, child, 1, params(kWrap, kWrap, [](Params& p) { p.leftToRight = 2; }));
  add(layout, line, 2, params(kWrap, kWrap, [](Params& p) {
        p.orientation = Params::kVertical;
        p.guideBegin = 30;
      }));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(child.getLeft(), 30);
}

TEST(ConstraintLayout, KeepsChildrenBehindABarrier) {
  ConstraintLayout layout;
  TestView narrow(20, 10);
  TestView wide(40, 10);
  TestView after(10, 10);
  Barrier barrier;
  barrier.setType(Barrier::Type::End);
  barrier.setReferencedIds({1, 2});
  add(layout, barrier, 3, params(kWrap, kWrap));
  add(layout, narrow, 1, params(kWrap, kWrap, atTopStart));
  add(layout, wide, 2, params(kWrap, kWrap, atTopStart));
  add(layout, after, 4, params(kWrap, kWrap, [](Params& p) {
        p.startToEnd = 3;
        p.topToTop = kParent;
      }));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(after.getLeft(), 40);
  barrier.setMargin(5);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(after.getLeft(), 45);
  layout.setLayoutDirection(LayoutDirection::Rtl);
  barrier.setMargin(0);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(after), (Frame{50, 0, 60, 10}));
  wide.setVisibility(Visibility::Gone);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(after.getRight(), 80);
}

TEST(ConstraintLayout, GivesTheVisibilityOfAGroup) {
  ConstraintLayout layout;
  TestView a(20, 10);
  TestView b(20, 10);
  Group group;
  group.setVisibility(Visibility::Invisible);
  group.setReferencedIds({1, 3});
  EXPECT_EQ(group.getReferencedIds(), (std::vector<int32_t>{1, 3}));
  add(layout, group, 3, params(kWrap, kWrap));
  add(layout, a, 1, params(kWrap, kWrap, atTopLeft));
  add(layout, b, 2, params(kWrap, kWrap, atTopLeft));
  EXPECT_EQ(a.getVisibility(), Visibility::Visible);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(a.getVisibility(), Visibility::Invisible);
  EXPECT_EQ(b.getVisibility(), Visibility::Visible);
  group.addView(b);
  group.setVisibility(Visibility::Gone);
  EXPECT_EQ(a.getVisibility(), Visibility::Gone);
  EXPECT_EQ(b.getVisibility(), Visibility::Gone);
  EXPECT_EQ(group.removeView(a), 0);
  EXPECT_EQ(group.removeView(a), -1);
  group.setVisibility(Visibility::Visible);
  EXPECT_EQ(a.getVisibility(), Visibility::Gone);
  EXPECT_EQ(b.getVisibility(), Visibility::Visible);
}

TEST(ConstraintLayout, MovesAChildToAPlaceholder) {
  ConstraintLayout layout;
  TestView a(10, 20);
  Placeholder placeholder;
  add(layout, a, 1, params(kWrap, kWrap, atTopLeft));
  add(layout, placeholder, 2, params(kWrap, kWrap, [](Params& p) {
        p.rightToRight = kParent;
        p.bottomToBottom = kParent;
      }));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 10, 20}));
  EXPECT_EQ(placeholder.getVisibility(), Visibility::Invisible);

  placeholder.setContentId(1);
  EXPECT_EQ(a.getVisibility(), Visibility::Gone);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(placeholder.getContent(), &a);
  EXPECT_EQ(a.getVisibility(), Visibility::Visible);
  EXPECT_EQ(frameOf(a), (Frame{90, 80, 100, 100}));
  EXPECT_EQ(frameOf(placeholder), frameOf(a));

  placeholder.setContentId(View::kNoId);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(placeholder.getContent(), nullptr);
  EXPECT_EQ(placeholder.getVisibility(), Visibility::Invisible);
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 10, 20}));
}

TEST(ConstraintLayout, ForgetsTheContentOfAPlaceholder) {
  ConstraintLayout layout;
  Placeholder placeholder;
  add(layout, placeholder, 1, params(kWrap, kWrap));
  {
    TestView a(10, 20);
    add(layout, a, 2, params(kWrap, kWrap, atTopLeft));
    placeholder.setContentId(2);
    measureAndLayout(layout, 100, 100);
    EXPECT_EQ(placeholder.getContent(), &a);
  }
  EXPECT_EQ(placeholder.getContent(), nullptr);
  measureAndLayout(layout, 100, 100);
  placeholder.setContentId(3);
}

TEST(ConstraintLayout, HasOnlyItsOwnChildrenInAPlaceholder) {
  ConstraintLayout layout;
  layout.setId(1);
  FrameLayout frame;
  ConstraintLayout inner;
  TestView inFrame(10, 20);
  TestView inInner(10, 20);
  inFrame.setId(4);
  frame.addView(&inFrame);
  add(inner, inInner, 5, params(kWrap, kWrap, atTopLeft));
  add(layout, frame, 2, params(kWrap, kWrap, atTopLeft));
  add(layout, inner, 3, params(kWrap, kWrap, atTopLeft));
  Placeholder placeholder;
  add(layout, placeholder, 6, params(kWrap, kWrap, atTopLeft));

  for (const int32_t id : {1, 4, 5}) {
    placeholder.setContentId(id);
    for (const View* view : std::initializer_list<const View*>{&layout, &inFrame, &inInner}) {
      EXPECT_EQ(view->getVisibility(), Visibility::Visible) << id;
    }
    measureAndLayout(layout, 100, 100);
    EXPECT_EQ(placeholder.getContent(), nullptr);
  }
}

TEST(ConstraintLayout, FlowsItsChildren) {
  ConstraintLayout layout;
  TestView a(10, 10);
  TestView b(10, 6);
  TestView c(10, 10);
  Flow flow;
  flow.setReferencedIds({1, 2, 3});
  flow.setHorizontalStyle(Flow::ChainStyle::Packed);
  flow.setHorizontalGap(5);
  flow.setPadding(2, 3, 4, 5);
  add(layout, flow, 4, params(kWrap, kWrap, atTopLeft));
  add(layout, a, 1, params(kWrap, kWrap));
  add(layout, b, 2, params(kWrap, kWrap));
  add(layout, c, 3, params(kWrap, kWrap));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(flow), (Frame{0, 0, 46, 18}));
  EXPECT_EQ(frameOf(a), (Frame{2, 3, 12, 13}));
  EXPECT_EQ(frameOf(b), (Frame{17, 5, 27, 11}));
  EXPECT_EQ(frameOf(c), (Frame{32, 3, 42, 13}));

  flow.setVerticalAlign(Flow::VerticalAlign::Top);
  flow.setWrapMode(Flow::WrapMode::Chain);
  flow.setMaxElementsWrap(2);
  flow.setVerticalGap(1);
  flow.setPadding(0, 0, 0, 0);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(flow), (Frame{0, 0, 25, 21}));
  EXPECT_EQ(b.getTop(), 0);
  EXPECT_EQ(c.getTop(), 11);

  flow.setVisibility(Visibility::Gone);
  EXPECT_EQ(b.getVisibility(), Visibility::Gone);
}

// What Android gives, but for the margin, which it loses.
TEST(ConstraintLayout, KeepsTheConnectionsOfAFlowForAnotherWidth) {
  struct Case {
    const char* name;
    std::function<void(Params&)> connect;
    Frame flowFrame;
    // Where the flow and its last view are after another width, if that is somewhere else. Nothing
    // is on the left of such a flow, so it stays connected to its last column.
    std::optional<std::pair<Frame, Frame>> again;
  };
  const Case cases[] = {
      {"left", [](Params& p) { p.leftToLeft = kParent; }, {0, 0, 130, 10}, std::nullopt},
      {"end", [](Params& p) { p.endToEnd = kParent; }, {0, 0, 130, 10}, std::nullopt},
      {"both",
       [](Params& p) {
         p.leftToLeft = kParent;
         p.rightToRight = kParent;
       },
       {85, 0, 215, 10},
       std::nullopt},
      {"left with a margin",
       [](Params& p) {
         p.leftToLeft = kParent;
         p.leftMargin = 7;
       },
       {7, 0, 137, 10},
       std::nullopt},
      {"right",
       [](Params& p) { p.rightToRight = kParent; },
       {170, 0, 300, 10},
       std::pair{Frame{170, 0, 300, 10}, Frame{140, 0, 170, 10}}},
      {"none",
       [](Params&) {},
       {0, 0, 130, 10},
       std::pair{Frame{30, 0, 160, 10}, Frame{0, 0, 30, 10}}},
  };
  for (const auto mode :
       {Flow::WrapMode::Chain, Flow::WrapMode::Aligned, Flow::WrapMode::ChainNew}) {
    for (const Case& each : cases) {
      SCOPED_TRACE(each.name + std::string(", mode ") + std::to_string(static_cast<int>(mode)));
      const auto framesFor = [&](std::initializer_list<int32_t> widths) {
        ConstraintLayout layout;
        layout.setLayoutDirection(LayoutDirection::Rtl);
        TestView views[] = {{40, 10}, {60, 10}, {30, 10}, {20, 10}};
        for (int32_t i = 0; i < 3; ++i) add(layout, views[i], i + 1, params(kWrap, kWrap));
        add(layout, views[3], 4, params(kWrap, kWrap, [](Params& p) {
              p.leftToLeft = 5;
              p.topToBottom = 5;
            }));
        Flow flow;
        flow.setOrientation(Flow::Orientation::Vertical);
        flow.setWrapMode(mode);
        flow.setMaxElementsWrap(1);
        flow.setReferencedIds({1, 2, 3});
        add(layout, flow, 5, params(kWrap, kWrap, [&](Params& p) {
              p.topToTop = kParent;
              each.connect(p);
            }));
        for (const int32_t width : widths) measureAndLayout(layout, width, 100);
        std::vector<Frame> frames{frameOf(flow)};
        for (const TestView& view : views) frames.push_back(frameOf(view));
        return frames;
      };
      std::vector<Frame> wanted = framesFor({300});
      EXPECT_EQ(wanted[0], each.flowFrame);
      const std::vector<Frame> frames = framesFor({200, 300});
      if (each.again && mode != Flow::WrapMode::Aligned) {
        const auto& [flowFrame, lastFrame] = *each.again;
        wanted[0] = flowFrame;
        wanted[3] = lastFrame;
        // It is connected to the left of the flow.
        wanted[4] = {flowFrame[0], 10, flowFrame[0] + 20, 20};
      } else {
        EXPECT_EQ(framesFor({200, 300, 200}), framesFor({200}));
      }
      EXPECT_EQ(frames, wanted);
    }
  }
}

// What Android gives, with a request before each measure and without.
TEST(ConstraintLayout, DisconnectsWhatNoLongerFitsInAnAlignedFlow) {
  for (const bool requests : {false, true}) {
    ConstraintLayout layout;
    TestView a(80, 10);
    TestView b(80, 10);
    Flow flow;
    flow.setReferencedIds({1, 2});
    flow.setWrapMode(Flow::WrapMode::Aligned);
    add(layout, a, 1, params(80, 10));
    add(layout, b, 2, params(80, 10));
    add(layout, flow, 3, params(Params::kMatchConstraint, kWrap, [](Params& p) {
          atTopLeft(p);
          p.rightToRight = kParent;
        }));
    measureAndLayout(layout, 200, 100);
    EXPECT_EQ(frameOf(flow), (Frame{0, 0, 200, 10}));
    EXPECT_EQ(frameOf(a), (Frame{13, 0, 93, 10}));
    EXPECT_EQ(frameOf(b), (Frame{107, 0, 187, 10}));

    if (requests) a.requestLayout();
    measureAndLayout(layout, 50, 100);
    EXPECT_EQ(frameOf(flow), (Frame{0, 0, 50, 0}));
    EXPECT_EQ(frameOf(a), requests ? (Frame{0, 0, 80, 10}) : (Frame{13, -3, 93, 7}));
    EXPECT_EQ(frameOf(b), requests ? (Frame{0, 0, 80, 10}) : (Frame{107, -3, 187, 7}));
  }
}

// Before it is measured again a flow is solved with the lines it had.
TEST(ConstraintLayout, KeepsTheSizeOfAFlowThatGetsAnotherOrientation) {
  ConstraintLayout layout;
  TestView views[3] = {{40, 10}, {40, 10}, {40, 10}};
  for (int32_t i = 0; i < 3; ++i) add(layout, views[i], i + 1, params(kWrap, kWrap));
  Flow flow;
  flow.setReferencedIds({1, 2, 3});
  flow.setWrapMode(Flow::WrapMode::Chain);
  flow.setMaxElementsWrap(2);
  add(layout, flow, 4, params(Params::kMatchConstraint, Params::kMatchConstraint, [](Params& p) {
        atTopLeft(p);
        p.rightToRight = kParent;
        p.bottomToBottom = kParent;
      }));
  layout.measure(MeasureSpec::atMost(200), MeasureSpec::exactly(100));
  flow.setOrientation(Flow::Orientation::Vertical);
  for (int i = 0; i < 2; ++i) {
    measureAndLayout(layout, MeasureSpec::atMost(200), MeasureSpec::exactly(101));
    EXPECT_EQ(flow.getWidth(), 80);
  }
}

// One that is gone is not measured again, and still has the lines it had.
TEST(ConstraintLayout, ForgetsAViewThatLeavesAFlowThatIsGone) {
  for (const auto mode : {Flow::WrapMode::None, Flow::WrapMode::Chain, Flow::WrapMode::Aligned}) {
    ConstraintLayout layout;
    TestView a(10, 10);
    TestView c(10, 10);
    Flow flow;
    flow.setReferencedIds({1, 2});
    flow.setWrapMode(mode);
    add(layout, a, 1, params(kWrap, kWrap));
    {
      TestView largest(20, 20);
      add(layout, largest, 2, params(kWrap, kWrap));
      add(layout, c, 3, params(kWrap, kWrap));
      add(layout, flow, 4, params(kWrap, kWrap, atTopLeft));
      measureAndLayout(layout, 200, 100);
      EXPECT_EQ(frameOf(flow), (Frame{0, 0, 30, 20}));

      flow.setVisibility(Visibility::Gone);
      flow.setReferencedIds({3, 1, 2});
      measureAndLayout(layout, 200, 100);
    }
    measureAndLayout(layout, 200, 100);

    flow.setVisibility(Visibility::Visible);
    measureAndLayout(layout, 200, 100);
    EXPECT_EQ(frameOf(flow), (Frame{0, 0, 20, 10}));
  }
}

TEST(ConstraintLayout, HasTwoFlowsWithEachOther) {
  ConstraintLayout layout;
  TestView a(20, 10);
  Flow flows[2];
  flows[0].setReferencedIds({1, 3});
  flows[1].setReferencedIds({2});
  add(layout, a, 1, params(kWrap, kWrap));
  add(layout, flows[0], 2, params(kWrap, kWrap, atTopLeft));
  add(layout, flows[1], 3, params(kWrap, kWrap, atTopLeft));
  // Android has a stack overflow here. This one only has to end.
  measureAndLayout(layout, 200, 100);
  measureAndLayout(layout, 100, 100);

  // What Android gives for a flow with one that is empty, which it has the size of from the second
  // measure on.
  flows[1].setReferencedIds({});
  measureAndLayout(layout, 200, 100);
  EXPECT_EQ(frameOf(flows[0]), (Frame{0, 0, 20, 10}));
  EXPECT_EQ(frameOf(a), (Frame{-19, 0, 0, 10}));
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(frameOf(flows[0]), (Frame{0, 0, 20, 10}));
  EXPECT_EQ(frameOf(a), (Frame{0, 0, 20, 10}));
}

TEST(ConstraintLayout, ForgetsAChildThatLeaves) {
  ConstraintLayout layout;
  Barrier barrier;
  barrier.setType(Barrier::Type::Right);
  barrier.setReferencedIds({1});
  TestView b(10, 10);
  {
    TestView a(20, 10);
    add(layout, a, 1, params(kWrap, kWrap, atTopLeft));
    add(layout, barrier, 2, params(kWrap, kWrap));
    add(layout, b, 3, params(kWrap, kWrap, [](Params& p) {
          p.leftToRight = 1;
          p.topToTop = kParent;
        }));
    measureAndLayout(layout, 100, 100);
    EXPECT_EQ(b.getLeft(), 20);
  }
  EXPECT_EQ(layout.getViewById(1), nullptr);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(b.getLeft(), 0);
  layout.removeView(&barrier);
  measureAndLayout(layout, 100, 100);
  EXPECT_EQ(b.getLeft(), 0);
}

TEST(ConstraintLayout, MayBeDestroyedBeforeItsChildren) {
  std::optional<ConstraintLayout> layout(std::in_place);
  TestView child(10, 10);
  Placeholder placeholder;
  Flow flow;
  flow.setReferencedIds({1});
  add(*layout, child, 1, params(kWrap, kWrap));
  add(*layout, flow, 2, params(kWrap, kWrap));
  add(*layout, placeholder, 3, params(kWrap, kWrap));
  placeholder.setContentId(1);
  measureAndLayout(*layout, 100, 100);
  EXPECT_EQ(placeholder.getContent(), &child);
  layout.reset();
  EXPECT_EQ(placeholder.getContent(), nullptr);
  EXPECT_EQ(flow.getParent(), nullptr);
  flow.measure(MeasureSpec::atMost(50), MeasureSpec::atMost(50));
  EXPECT_EQ(flow.getMeasuredWidth(), 0);

  ConstraintLayout other;
  other.addView(&flow);
  other.addView(&child);
  measureAndLayout(other, 100, 100);
  EXPECT_EQ(child.getWidth(), 10);
}

TEST(ConstraintLayout, WorksInOthers) {
  ConstraintLayout outer;
  ConstraintLayout inner;
  TestView child(20, 10);
  add(inner, child, 1, params(kWrap, kWrap, [](Params& p) {
        atTopLeft(p);
        p.leftMargin = 7;
      }));
  add(outer, inner, 2, params(kWrap, kWrap, [](Params& p) {
        p.rightToRight = kParent;
        p.bottomToBottom = kParent;
      }));
  measureAndLayout(outer, 100, 100);
  EXPECT_EQ(frameOf(inner), (Frame{73, 90, 100, 100}));
  EXPECT_EQ(frameOf(child), (Frame{7, 0, 27, 10}));
  child.wantedWidth = 30;
  child.requestLayout();
  measureAndLayout(outer, 100, 100);
  EXPECT_EQ(frameOf(inner), (Frame{63, 90, 100, 100}));
}

TEST(ConstraintLayout, TakesTheParamsOfOthers) {
  ConstraintLayout layout;
  TestView child(10, 10);
  auto margins = std::make_shared<MarginLayoutParams>(20, 30);
  margins->setMargins(1, 2, 3, 4);
  layout.addView(&child, -1, margins);
  const auto* made = dynamic_cast<const Params*>(child.getLayoutParams().get());
  ASSERT_NE(made, nullptr);
  EXPECT_EQ(made->width, 20);
  EXPECT_EQ(made->bottomMargin, 4);
  Params connected(1, 2);
  connected.leftToRight = 5;
  connected.dimensionRatio = "2:1";
  const Params copy(static_cast<const LayoutParams&>(connected));
  EXPECT_EQ(copy.leftToRight, 5);
  EXPECT_EQ(copy.dimensionRatio, "2:1");
}
