#include <gtest/gtest.h>

#include <map>
#include <memory>
#include <vector>

#include "constraint/Barrier.h"
#include "constraint/ConstraintWidgetContainer.h"
#include "constraint/Flow.h"
#include "constraint/Guideline.h"

using namespace hydroid::view;
using namespace hydroid::view::constraint;

namespace {

using Type = ConstraintAnchor::Type;

// A layout whose children have the content they are made with.
class Layout : public Measurer {
 public:
  Layout(int32_t width, int32_t height) {
    root.setSize(kHorizontal, width);
    root.setSize(kVertical, height);
  }

  void wrap(size_t orientation) { root.behaviour[orientation] = Behaviour::WrapContent; }

  ConstraintWidget& addChild(int32_t width, int32_t height, int32_t baseline = 0) {
    widgets_.push_back(std::make_unique<ConstraintWidget>());
    ConstraintWidget& widget = *widgets_.back();
    content_[&widget] = {width, height, baseline};
    widget.behaviour = {Behaviour::WrapContent, Behaviour::WrapContent};
    widget.hasBaseline = baseline > 0;
    root.add(widget);
    return widget;
  }

  void solve() {
    for (ConstraintWidget* child : root.getChildren()) {
      if (VirtualLayout* layout = child->asVirtualLayout()) layout->updateConstraints();
    }
    root.measure(0, 0);
  }

  void measure(ConstraintWidget& widget, Measure& measure) override {
    if (VirtualLayout* layout = widget.asVirtualLayout()) {
      PerOrientation<MeasureSpec> specs;
      for (const size_t orientation : {kHorizontal, kVertical}) {
        specs[orientation] = measure.behaviour[orientation] == Behaviour::WrapContent
                                 ? MeasureSpec::atMost(root.size[orientation])
                                 : MeasureSpec::exactly(measure.size[orientation]);
      }
      layout->measure(specs[kHorizontal], specs[kVertical]);
      measure.measuredSize = {layout->getMeasuredWidth(), layout->getMeasuredHeight()};
      widget.measureRequested = false;
      return;
    }
    const Content& content = content_[&widget];
    const PerOrientation<Int> wrapped{content.width, content.height};
    for (const size_t orientation : {kHorizontal, kVertical}) {
      const bool isGiven = measure.behaviour[orientation] == Behaviour::Fixed ||
                           (measure.behaviour[orientation] == Behaviour::MatchConstraint &&
                            measure.strategy != Measure::Strategy::SelfDimensions);
      measure.measuredSize[orientation] =
          isGiven ? measure.size[orientation] : wrapped[orientation];
    }
    measure.measuredBaseline = content.baseline;
    measure.measuredNeedsSolverPass = false;
    widget.measureRequested = false;
  }
  void didMeasures() override {}

  ConstraintWidgetContainer root{*this};

 private:
  struct Content {
    int32_t width = 0;
    int32_t height = 0;
    int32_t baseline = 0;
  };

  std::vector<std::unique_ptr<ConstraintWidget>> widgets_;
  std::map<const ConstraintWidget*, Content> content_;
};

void connect(ConstraintWidget& from, Type fromSide, ConstraintWidget& to, Type toSide,
             int32_t margin = 0, int32_t goneMargin = ConstraintAnchor::kNoGoneMargin) {
  from.immediateConnect(fromSide, to, toSide, margin, goneMargin);
}

// To the same sides of the layout.
void fillWidth(ConstraintWidget& widget, ConstraintWidget& root) {
  connect(widget, Type::Left, root, Type::Left);
  connect(widget, Type::Right, root, Type::Right);
}

void makeChain(ConstraintWidget& root, const std::vector<ConstraintWidget*>& widgets) {
  for (size_t i = 0; i < widgets.size(); i++) {
    const bool isFirst = i == 0;
    const bool isLast = i == widgets.size() - 1;
    connect(*widgets[i], Type::Left, isFirst ? root : *widgets[i - 1],
            isFirst ? Type::Left : Type::Right);
    connect(*widgets[i], Type::Right, isLast ? root : *widgets[i + 1],
            isLast ? Type::Right : Type::Left);
  }
}

std::vector<int32_t> frame(const ConstraintWidget& widget) {
  return {widget.getX(), widget.getY(), widget.getWidth(), widget.getHeight()};
}

using Frame = std::vector<int32_t>;

}  // namespace

TEST(ConstraintWidget, IsAtTheStartWithNoConnections) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 10);
  layout.solve();
  EXPECT_EQ(frame(a), (Frame{0, 0, 20, 10}));
}

TEST(ConstraintWidget, IsBetweenItsTargetsByTheBias) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 10);
  fillWidth(a, layout.root);
  connect(a, Type::Top, layout.root, Type::Top, 10);
  connect(a, Type::Bottom, layout.root, Type::Bottom);
  a.bias = {0.25f, 0.5f};
  layout.solve();
  EXPECT_EQ(frame(a), (Frame{20, 50, 20, 10}));
}

TEST(ConstraintWidget, IsNextToOthers) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 10);
  ConstraintWidget& b = layout.addChild(15, 30);
  connect(a, Type::Right, layout.root, Type::Right, 5);
  connect(b, Type::Right, a, Type::Left, 3);
  connect(b, Type::Top, a, Type::Bottom, 7);
  layout.solve();
  EXPECT_EQ(frame(a), (Frame{75, 0, 20, 10}));
  EXPECT_EQ(frame(b), (Frame{57, 17, 15, 30}));
}

TEST(ConstraintWidget, MatchesTheSpaceBetweenItsTargets) {
  Layout layout(100, 100);
  ConstraintWidget& spread = layout.addChild(20, 10);
  ConstraintWidget& limited = layout.addChild(20, 10);
  ConstraintWidget& percent = layout.addChild(20, 10);
  for (ConstraintWidget* widget : {&spread, &limited, &percent}) {
    fillWidth(*widget, layout.root);
    widget->behaviour[kHorizontal] = Behaviour::MatchConstraint;
  }
  spread.left.margin = 10;
  limited.setMatchStyle(kHorizontal, MatchStyle::Spread, 0, 60, 1);
  percent.setMatchStyle(kHorizontal, MatchStyle::Percent, 0, 0, 0.5f);
  layout.solve();
  EXPECT_EQ(frame(spread), (Frame{10, 0, 90, 10}));
  EXPECT_EQ(frame(limited), (Frame{20, 0, 60, 10}));
  EXPECT_EQ(frame(percent), (Frame{25, 0, 50, 10}));
}

TEST(ConstraintWidget, KeepsItsRatio) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 10);
  fillWidth(a, layout.root);
  connect(a, Type::Top, layout.root, Type::Top);
  a.behaviour = {Behaviour::MatchConstraint, Behaviour::MatchConstraint};
  a.setDimensionRatio("2:1");
  layout.solve();
  EXPECT_EQ(frame(a), (Frame{0, 0, 100, 50}));
}

TEST(ConstraintWidget, ReadsRatios) {
  ConstraintWidget widget;
  widget.setDimensionRatio("16:9");
  EXPECT_FLOAT_EQ(widget.dimensionRatio, 16.0f / 9);
  EXPECT_EQ(widget.ratioSide, ConstraintWidget::RatioSide::Any);
  widget.setDimensionRatio("H,4:1");
  EXPECT_FLOAT_EQ(widget.dimensionRatio, 0.25f);
  EXPECT_EQ(widget.ratioSide, ConstraintWidget::RatioSide::Vertical);
  widget.setDimensionRatio("w,1.5");
  EXPECT_FLOAT_EQ(widget.dimensionRatio, 1.5f);
  EXPECT_EQ(widget.ratioSide, ConstraintWidget::RatioSide::Horizontal);
  for (const char* wrong : {"a", "1:0", ":", "-1", "1:,2", "1 2"}) {
    widget.setDimensionRatio(wrong);
    EXPECT_FLOAT_EQ(widget.dimensionRatio, 1.5f) << wrong;
  }
  widget.setDimensionRatio("");
  EXPECT_EQ(widget.dimensionRatio, 0);
}

TEST(ConstraintWidget, AlignsBaselines) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 30, 25);
  ConstraintWidget& b = layout.addChild(20, 20, 10);
  connect(a, Type::Top, layout.root, Type::Top, 5);
  connect(b, Type::Baseline, a, Type::Baseline);
  layout.solve();
  EXPECT_EQ(frame(a), (Frame{0, 5, 20, 30}));
  EXPECT_EQ(frame(b), (Frame{0, 20, 20, 20}));
}

TEST(ConstraintWidget, HasAnotherMarginToOneThatIsGone) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 10);
  ConstraintWidget& b = layout.addChild(15, 10);
  connect(a, Type::Left, layout.root, Type::Left, 8);
  connect(b, Type::Left, a, Type::Right, 4, 30);
  layout.solve();
  EXPECT_EQ(frame(b), (Frame{32, 0, 15, 10}));
  a.visibility = Visibility::Gone;
  layout.solve();
  EXPECT_EQ(frame(b), (Frame{30, 0, 15, 10}));
}

TEST(ConstraintWidget, IsOnACircle) {
  Layout layout(200, 200);
  ConstraintWidget& a = layout.addChild(20, 20);
  ConstraintWidget& b = layout.addChild(10, 10);
  connect(a, Type::Left, layout.root, Type::Left, 90);
  connect(a, Type::Top, layout.root, Type::Top, 90);
  b.connectCircle(a, 90, 50);
  layout.solve();
  EXPECT_EQ(frame(b), (Frame{145, 95, 10, 10}));
}

TEST(ConstraintWidget, IsInAChainOfAnyStyle) {
  const auto positions = [](ChainStyle style, float bias) {
    Layout layout(110, 100);
    ConstraintWidget& a = layout.addChild(10, 10);
    ConstraintWidget& b = layout.addChild(10, 10);
    ConstraintWidget& c = layout.addChild(10, 10);
    makeChain(layout.root, {&a, &b, &c});
    a.chainStyle[kHorizontal] = style;
    a.bias[kHorizontal] = bias;
    layout.solve();
    return Frame{a.getX(), b.getX(), c.getX()};
  };
  EXPECT_EQ(positions(ChainStyle::Spread, 0.5f), (Frame{20, 50, 80}));
  EXPECT_EQ(positions(ChainStyle::SpreadInside, 0.5f), (Frame{0, 50, 100}));
  EXPECT_EQ(positions(ChainStyle::Packed, 0.5f), (Frame{40, 50, 60}));
  EXPECT_EQ(positions(ChainStyle::Packed, 0.25f), (Frame{20, 30, 40}));
}

TEST(ConstraintWidget, SharesAChainByWeight) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(10, 10);
  ConstraintWidget& b = layout.addChild(20, 10);
  ConstraintWidget& c = layout.addChild(10, 10);
  makeChain(layout.root, {&a, &b, &c});
  for (ConstraintWidget* widget : {&a, &c}) {
    widget->behaviour[kHorizontal] = Behaviour::MatchConstraint;
  }
  a.weight[kHorizontal] = 1;
  c.weight[kHorizontal] = 3;
  layout.solve();
  EXPECT_EQ(frame(a), (Frame{0, 0, 20, 10}));
  EXPECT_EQ(frame(b), (Frame{20, 0, 20, 10}));
  EXPECT_EQ(frame(c), (Frame{40, 0, 60, 10}));
}

TEST(ConstraintWidget, LeavesOutWhatIsGoneFromAChain) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 10);
  ConstraintWidget& b = layout.addChild(20, 10);
  ConstraintWidget& c = layout.addChild(20, 10);
  makeChain(layout.root, {&a, &b, &c});
  b.visibility = Visibility::Gone;
  layout.solve();
  EXPECT_EQ(a.getX(), 20);
  EXPECT_EQ(c.getX(), 60);
}

TEST(ConstraintWidget, IsConnectedToGuidelines) {
  Layout layout(100, 200);
  Guideline percent;
  Guideline end;
  percent.setOrientation(Guideline::kVerticalLine);
  percent.setPercent(0.3f);
  end.setOrientation(Guideline::kHorizontalLine);
  end.setEnd(40);
  layout.root.add(percent);
  layout.root.add(end);
  ConstraintWidget& a = layout.addChild(20, 10);
  a.behaviour[kHorizontal] = Behaviour::MatchConstraint;
  connect(a, Type::Left, percent, Type::Left);
  connect(a, Type::Right, layout.root, Type::Right);
  connect(a, Type::Bottom, end, Type::Top);
  layout.solve();
  EXPECT_EQ(frame(percent), (Frame{30, 0, 0, 200}));
  EXPECT_EQ(frame(end), (Frame{0, 160, 100, 0}));
  EXPECT_EQ(frame(a), (Frame{30, 150, 70, 10}));
}

TEST(ConstraintWidget, IsConnectedToBarriers) {
  for (const bool wraps : {false, true}) {
    Layout layout(200, 200);
    if (wraps) layout.wrap(kHorizontal);
    ConstraintWidget& a = layout.addChild(20, 10);
    ConstraintWidget& b = layout.addChild(35, 10);
    ConstraintWidget& c = layout.addChild(10, 10);
    Barrier barrier;
    barrier.side = Barrier::Side::Right;
    barrier.margin = 5;
    barrier.add(&a);
    barrier.add(&b);
    layout.root.add(barrier);
    connect(a, Type::Left, layout.root, Type::Left);
    connect(b, Type::Left, layout.root, Type::Left);
    connect(c, Type::Left, barrier, Type::Right);
    layout.solve();
    EXPECT_EQ(barrier.getX(), 40);
    EXPECT_EQ(c.getX(), 40);
    EXPECT_EQ(layout.root.getWidth(), wraps ? 50 : 200);
  }
}

TEST(ConstraintWidget, WrapsItsChildren) {
  Layout layout(200, 200);
  layout.wrap(kHorizontal);
  layout.wrap(kVertical);
  ConstraintWidget& a = layout.addChild(20, 10);
  ConstraintWidget& b = layout.addChild(30, 40);
  connect(a, Type::Left, layout.root, Type::Left, 5);
  connect(a, Type::Top, layout.root, Type::Top, 6);
  connect(b, Type::Left, a, Type::Right, 7);
  connect(b, Type::Right, layout.root, Type::Right, 8);
  connect(b, Type::Top, a, Type::Bottom);
  layout.solve();
  EXPECT_EQ(layout.root.getWidth(), 70);
  EXPECT_EQ(layout.root.getHeight(), 56);
  EXPECT_EQ(frame(b), (Frame{32, 16, 30, 40}));
  EXPECT_FALSE(layout.root.isMeasuredTooSmall(kHorizontal));
}

TEST(ConstraintWidget, IsTooSmallForItsChildren) {
  Layout layout(50, 50);
  layout.wrap(kHorizontal);
  ConstraintWidget& a = layout.addChild(80, 10);
  connect(a, Type::Left, layout.root, Type::Left);
  layout.solve();
  EXPECT_EQ(layout.root.getWidth(), 50);
  EXPECT_TRUE(layout.root.isMeasuredTooSmall(kHorizontal));
}

TEST(ConstraintWidget, LeavesItsContainerWhenDestroyed) {
  Layout layout(100, 100);
  ConstraintWidget& a = layout.addChild(20, 10);
  {
    ConstraintWidget b;
    layout.root.add(b);
    connect(a, Type::Left, b, Type::Right);
  }
  EXPECT_EQ(layout.root.getChildren().size(), 1u);
  EXPECT_FALSE(a.left.isConnected());
  layout.solve();
  EXPECT_EQ(frame(a), (Frame{0, 0, 20, 10}));
}

TEST(Flow, PutsItsWidgetsInALine) {
  Layout layout(110, 100);
  Flow flow;
  for (ConstraintWidget* widget :
       {&layout.addChild(20, 10), &layout.addChild(30, 20), &layout.addChild(10, 30)}) {
    flow.add(widget);
  }
  layout.root.add(flow);
  flow.behaviour = {Behaviour::Fixed, Behaviour::WrapContent};
  flow.setSize(kHorizontal, 110);
  flow.gap[kHorizontal] = 5;
  connect(flow, Type::Left, layout.root, Type::Left);
  connect(flow, Type::Top, layout.root, Type::Top, 40);
  layout.solve();
  EXPECT_EQ(frame(flow), (Frame{0, 40, 110, 30}));
  EXPECT_EQ(frame(*flow.widgets[0]), (Frame{10, 50, 20, 10}));
  EXPECT_EQ(frame(*flow.widgets[1]), (Frame{45, 45, 30, 20}));
  EXPECT_EQ(frame(*flow.widgets[2]), (Frame{90, 40, 10, 30}));
}

TEST(Flow, WrapsItsLines) {
  for (const bool isRtl : {false, true}) {
    Layout layout(100, 100);
    layout.root.isRtl = isRtl;
    Flow flow;
    for (ConstraintWidget* widget : {&layout.addChild(20, 10), &layout.addChild(30, 10),
                                     &layout.addChild(20, 10), &layout.addChild(30, 10)}) {
      flow.add(widget);
    }
    layout.root.add(flow);
    flow.behaviour = {Behaviour::Fixed, Behaviour::WrapContent};
    flow.setSize(kHorizontal, 60);
    flow.wrapMode = Flow::WrapMode::Chain;
    flow.style[kHorizontal] = ChainStyle::Packed;
    flow.lineBias[kHorizontal] = 0;
    flow.gap = {5, 7};
    connect(flow, Type::Left, layout.root, Type::Left);
    connect(flow, Type::Top, layout.root, Type::Top);
    layout.solve();
    EXPECT_EQ(frame(flow), (Frame{0, 0, 60, 27}));
    EXPECT_EQ(frame(*flow.widgets[0]), (Frame{isRtl ? 40 : 0, 0, 20, 10}));
    EXPECT_EQ(frame(*flow.widgets[1]), (Frame{isRtl ? 5 : 25, 0, 30, 10}));
    EXPECT_EQ(frame(*flow.widgets[2]), (Frame{isRtl ? 40 : 0, 17, 20, 10}));
    EXPECT_EQ(frame(*flow.widgets[3]), (Frame{isRtl ? 5 : 25, 17, 30, 10}));
  }
}

TEST(Flow, AlignsRowsAndColumns) {
  Layout layout(100, 100);
  Flow flow;
  for (ConstraintWidget* widget : {&layout.addChild(20, 10), &layout.addChild(30, 10),
                                   &layout.addChild(40, 10), &layout.addChild(10, 20)}) {
    flow.add(widget);
  }
  layout.root.add(flow);
  flow.behaviour = {Behaviour::WrapContent, Behaviour::WrapContent};
  flow.wrapMode = Flow::WrapMode::Aligned;
  flow.maxElements = 2;
  connect(flow, Type::Left, layout.root, Type::Left);
  connect(flow, Type::Top, layout.root, Type::Top);
  layout.solve();
  EXPECT_EQ(frame(flow), (Frame{0, 0, 70, 30}));
  EXPECT_EQ(frame(*flow.widgets[0]), (Frame{10, 0, 20, 10}));
  EXPECT_EQ(frame(*flow.widgets[1]), (Frame{40, 0, 30, 10}));
  EXPECT_EQ(frame(*flow.widgets[2]), (Frame{0, 15, 40, 10}));
  EXPECT_EQ(frame(*flow.widgets[3]), (Frame{50, 10, 10, 20}));
}

// The other sides of the guideline are at 0, and not where the guideline is.
TEST(Flow, HasNoPlaceForAGuidelineOfTheOtherOrientation) {
  for (const size_t orientation : {kHorizontal, kVertical}) {
    Layout layout(200, 100);
    ConstraintWidget& a = layout.addChild(20, 10);
    ConstraintWidget& b = layout.addChild(20, 10);
    Guideline guideline;
    guideline.setOrientation(Guideline::kHorizontalLine);
    guideline.setBegin(30);
    layout.root.add(guideline);
    Flow flow;
    flow.orientation = orientation;
    for (ConstraintWidget* widget : {&a, static_cast<ConstraintWidget*>(&guideline), &b}) {
      flow.add(widget);
    }
    layout.root.add(flow);
    flow.behaviour = {Behaviour::WrapContent, Behaviour::WrapContent};
    fillWidth(flow, layout.root);
    connect(flow, Type::Top, layout.root, Type::Top);
    connect(flow, Type::Bottom, layout.root, Type::Bottom);
    layout.solve();
    const bool isRow = orientation == kHorizontal;
    EXPECT_EQ(frame(flow), isRow ? (Frame{80, 45, 40, 10}) : (Frame{90, 40, 20, 20}));
    EXPECT_EQ(frame(a), isRow ? (Frame{80, 45, 20, 10}) : (Frame{90, 20, 20, 10}));
    EXPECT_EQ(frame(b), isRow ? (Frame{0, 45, 20, 10}) : (Frame{90, 0, 20, 10}));
  }
}
