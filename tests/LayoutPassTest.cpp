// What a child may do to its layout while that measures or lays it out. The job with ASan is the
// one that sees most of what goes wrong here.

#include <gtest/gtest.h>

#include <algorithm>
#include <functional>
#include <memory>
#include <stdexcept>
#include <string>
#include <type_traits>
#include <utility>
#include <vector>

#include "TestView.h"
#include "hydroid/view/Barrier.h"
#include "hydroid/view/ConstraintLayout.h"
#include "hydroid/view/Flow.h"
#include "hydroid/view/FrameLayout.h"
#include "hydroid/view/Gravity.h"
#include "hydroid/view/GridLayout.h"
#include "hydroid/view/LinearLayout.h"
#include "hydroid/view/Placeholder.h"
#include "hydroid/view/RelativeLayout.h"
#include "hydroid/view/TableLayout.h"
#include "hydroid/view/TableRow.h"

namespace hydroid::view {
namespace {

enum class When { Measure, Layout, Baseline, Visibility };

// Does something once, the `call`th time that it is measured or laid out, or so.
class ActingView : public TestView {
 public:
  explicit ActingView(int32_t id) : TestView(10 * id, 5 * id, id) { setId(id); }

  void act(When when, int call, std::function<void()> action) {
    when_ = when;
    callsLeft_ = call;
    action_ = std::move(action);
  }
  bool hasActed() const { return !action_; }

  int32_t getBaseline() override {
    called(When::Baseline);
    return TestView::getBaseline();
  }

 protected:
  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override {
    TestView::onMeasure(widthSpec, heightSpec);
    called(When::Measure);
  }
  void onLayout(bool, Int, Int, Int, Int) override { called(When::Layout); }
  void onVisibilityChanged() override { called(When::Visibility); }

 private:
  void called(When when) {
    if (action_ && when == when_ && --callsLeft_ == 0) std::exchange(action_, nullptr)();
  }

  When when_ = When::Measure;
  int callsLeft_ = 0;
  std::function<void()> action_;
};

template <class Layout>
std::shared_ptr<typename Layout::LayoutParams> paramsFor(int32_t id) {
  const LayoutParams size(LayoutParams::kMatchParent, LayoutParams::kWrapContent);
  auto params = std::make_shared<typename Layout::LayoutParams>(size);
  if constexpr (std::is_same_v<Layout, ConstraintLayout>) {
    params->width = id % 2 == 0 ? 0 : LayoutParams::kWrapContent;
    params->leftToLeft = ConstraintLayout::LayoutParams::kParentId;
    params->rightToRight = ConstraintLayout::LayoutParams::kParentId;
    if (id == 1) {
      params->topToTop = ConstraintLayout::LayoutParams::kParentId;
    } else {
      params->topToBottom = id - 1;
    }
  } else if constexpr (std::is_same_v<Layout, RelativeLayout>) {
    params->addRule(RelativeLayout::kBelow, id - 1);
  }
  return params;
}

template <class Layout>
struct Tree {
  explicit Tree(const std::vector<int32_t>& ids) {
    for (const int32_t id : ids) add(id);
  }

  ActingView& add(int32_t id, int32_t index = -1) {
    views.push_back(std::make_unique<ActingView>(id));
    root.addView(views.back().get(), index, paramsFor<Layout>(id));
    return *views.back();
  }
  void destroy(const View* view) {
    views.erase(std::find_if(views.begin(), views.end(),
                             [view](const auto& own) { return own.get() == view; }));
  }
  void run() {
    // Not exactly, for the children that are as wide as the layout to be measured again.
    measureAndLayout(root, MeasureSpec::atMost(200), MeasureSpec::atMost(300));
  }
  std::vector<std::pair<int32_t, Frame>> frames() const {
    std::vector<std::pair<int32_t, Frame>> found;
    for (int32_t i = 0; i < root.getChildCount(); ++i) {
      found.emplace_back(root.getChildAt(i)->getId(), frameOf(*root.getChildAt(i)));
    }
    return found;
  }

  Layout root;
  std::vector<std::unique_ptr<ActingView>> views;
};

struct Action {
  std::string name;
  // Whether it is something that the actor does to another child.
  bool toOther;
  std::function<void(ViewGroup& root, ActingView& child, std::function<void(int32_t)> add,
                     std::function<void()> destroy, std::function<void()> setParams)>
      run;
};

const std::vector<Action>& actions() {
  using Add = std::function<void(int32_t)>;
  using Do = std::function<void()>;
  static const std::vector<Action> all{
      {"sets its params", false,
       [](ViewGroup&, ActingView&, const Add&, const Do&, const Do& setParams) { setParams(); }},
      {"leaves", false,
       [](ViewGroup& root, ActingView& child, const Add&, const Do&, const Do&) {
         root.removeView(&child);
       }},
      {"adds one at the start", false,
       [](ViewGroup&, ActingView&, const Add& add, const Do&, const Do&) { add(0); }},
      {"adds one at the end", false,
       [](ViewGroup&, ActingView&, const Add& add, const Do&, const Do&) { add(-1); }},
      {"sets the params of another", true,
       [](ViewGroup&, ActingView&, const Add&, const Do&, const Do& setParams) { setParams(); }},
      {"removes another", true,
       [](ViewGroup& root, ActingView& child, const Add&, const Do&, const Do&) {
         root.removeView(&child);
       }},
      {"destroys another", true,
       [](ViewGroup&, ActingView&, const Add&, const Do& destroy, const Do&) { destroy(); }},
      {"puts one in the place of another", true,
       [](ViewGroup&, ActingView&, const Add& add, const Do& destroy, const Do&) {
         destroy();
         add(-1);
       }},
  };
  return all;
}

template <class Layout>
class LayoutPassTest : public testing::Test {};

using Layouts = testing::Types<FrameLayout, LinearLayout, RelativeLayout, GridLayout, TableLayout,
                               TableRow, ConstraintLayout>;
TYPED_TEST_SUITE(LayoutPassTest, Layouts, );

TYPED_TEST(LayoutPassTest, LetsAChildChangeTheChildren) {
  int acted = 0;
  for (const Action& action : actions()) {
    for (const When when : {When::Measure, When::Layout}) {
      for (int call = 1; call <= 3; ++call) {
        for (size_t actor = 0; actor < 3; ++actor) {
          for (size_t other = 0; other < 3; ++other) {
            if (action.toOther == (other == actor)) continue;
            SCOPED_TRACE(action.name + (when == When::Measure ? ", measure " : ", layout ") +
                         std::to_string(call) + ", child " + std::to_string(actor) + " to " +
                         std::to_string(other));
            Tree<TypeParam> tree({1, 2, 3});
            ActingView& target = *tree.views[action.toOther ? other : actor];
            tree.views[actor]->act(when, call, [&] {
              action.run(
                  tree.root, target, [&](int32_t index) { tree.add(4, index); },
                  [&] { tree.destroy(&target); },
                  [&] { target.setLayoutParams(paramsFor<TypeParam>(target.getId())); });
            });
            const bool hasActed = [&] {
              const ActingView& view = *tree.views[actor];
              tree.run();
              return view.hasActed();
            }();
            if (!hasActed) {
              if (!action.toOther) break;
              continue;
            }
            ++acted;

            // The next one has nothing left of what the change came into.
            tree.root.requestLayout();
            for (const auto& view : tree.views) view->requestLayout();
            tree.run();
            std::vector<int32_t> ids;
            for (int32_t i = 0; i < tree.root.getChildCount(); ++i) {
              ids.push_back(tree.root.getChildAt(i)->getId());
            }
            Tree<TypeParam> fresh(ids);
            fresh.run();
            EXPECT_EQ(tree.frames(), fresh.frames());
            if (!action.toOther) break;
          }
        }
      }
    }
  }
  // Each child is measured and laid out at least once.
  EXPECT_GE(acted, 2 * (4 * 3 + 4 * 3 * 2));
}

// Has all children on one baseline, where the layout can.
template <class Layout>
void alignBaselines(Tree<Layout>& tree) {
  for (const auto& view : tree.views) {
    const auto params = std::make_shared<typename Layout::LayoutParams>(
        LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent));
    const int32_t id = view->getId();
    if constexpr (std::is_same_v<Layout, ConstraintLayout>) {
      if (id > 1) params->baselineToBaseline = id - 1;
    } else if constexpr (std::is_same_v<Layout, RelativeLayout>) {
      if (id > 1) params->addRule(RelativeLayout::kAlignBaseline, id - 1);
    } else if constexpr (std::is_same_v<Layout, GridLayout>) {
      params->row = GridLayout::Spec(GridLayout::kUndefined, 1, GridLayout::Alignment::Baseline);
    }
    view->setLayoutParams(params);
  }
}

TYPED_TEST(LayoutPassTest, LetsAChildChangeTheChildrenAsItIsAskedForItsBaseline) {
  int acted = 0;
  for (const bool destroys : {false, true}) {
    for (int call = 1; call <= 4; ++call) {
      for (size_t actor = 0; actor < 3; ++actor) {
        for (size_t other = 0; other < 3; ++other) {
          if (other == actor) continue;
          SCOPED_TRACE(std::to_string(call) + ", child " + std::to_string(actor) + " to " +
                       std::to_string(other) + (destroys ? ", destroys" : ""));
          Tree<TypeParam> tree({1, 2, 3});
          alignBaselines(tree);
          ActingView& view = *tree.views[actor];
          View* const target = tree.views[other].get();
          view.act(When::Baseline, call, [&] {
            if (destroys) {
              tree.destroy(target);
            } else {
              tree.root.removeView(target);
            }
          });
          tree.run();
          if (!view.hasActed()) continue;
          ++acted;
          tree.root.requestLayout();
          tree.run();
          EXPECT_EQ(tree.root.getChildCount(), 2);
        }
      }
    }
  }
  const bool alignsAll = std::is_same_v<TypeParam, GridLayout> ||
                         std::is_same_v<TypeParam, RelativeLayout> ||
                         std::is_same_v<TypeParam, ConstraintLayout>;
  if (alignsAll) {
    EXPECT_GE(acted, 2 * 3 * 2);
  }
}

// The params of the new parent have none of what the old one looks for in them.
TYPED_TEST(LayoutPassTest, LetsAChildGoToAnotherKindOfParent) {
  for (const When when : {When::Measure, When::Layout, When::Baseline}) {
    for (int call = 1; call <= 3; ++call) {
      Tree<TypeParam> tree({1, 2, 3});
      if (when == When::Baseline) alignBaselines(tree);
      ViewGroup other;
      ActingView& child = *tree.views[1];
      child.act(when, call, [&] {
        tree.root.removeView(&child);
        other.addView(&child, -1, std::make_shared<LayoutParams>(1, 1));
        child.setLayoutParams(std::make_shared<LayoutParams>(1, 1));
      });
      tree.run();
      if (when != When::Baseline && call == 1) {
        EXPECT_TRUE(child.hasActed());
      }
      if (!child.hasActed()) continue;
      EXPECT_EQ(child.getParent(), &other);
      EXPECT_EQ(tree.root.getChildCount(), 2);
    }
  }
}

TEST(LayoutPass, LetsAChildGoAsALinearLayoutIsAskedForItsBaseline) {
  Tree<LinearLayout> tree({1, 2});
  tree.root.setOrientation(LinearLayout::Orientation::Vertical);
  tree.root.setBaselineAlignedChildIndex(1);
  tree.run();
  ViewGroup other;
  ActingView& child = *tree.views[1];
  child.act(When::Baseline, 1, [&] {
    tree.root.removeView(&child);
    other.addView(&child, -1, std::make_shared<LayoutParams>(1, 1));
  });
  EXPECT_EQ(tree.root.getBaseline(), 5 + 2);
  EXPECT_EQ(child.getParent(), &other);
}

// The cells are found out again for the second one, and the baselines with them.
TEST(LayoutPass, LetsAChildOfAGridGoAsItIsPlacedAgain) {
  for (int call = 1; call <= 6; ++call) {
    Tree<GridLayout> tree({1, 2, 3});
    alignBaselines(tree);
    tree.views[1]->act(When::Layout, 1, [&] {
      const auto params = std::make_shared<GridLayout::LayoutParams>(
          LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent));
      tree.views[0]->act(When::Baseline, call, [&] { tree.root.removeView(tree.views[2].get()); });
      tree.views[1]->setLayoutParams(params);
    });
    tree.run();
    EXPECT_TRUE(tree.views[1]->hasActed());
    if (call == 1) {
      EXPECT_EQ(tree.root.getChildCount(), 2);
    }
  }
}

TEST(LayoutPass, LetsACellChangeTheRows) {
  for (const When when : {When::Measure, When::Layout}) {
    for (int call = 1; call <= 2; ++call) {
      for (const size_t destroyed : {size_t{0}, size_t{2}}) {
        TableLayout table;
        table.setStretchAllColumns(true);
        std::vector<std::unique_ptr<TableRow>> rows;
        std::vector<std::unique_ptr<ActingView>> cells;
        for (size_t i = 0; i < 6; ++i) {
          if (i % 2 == 0) {
            rows.push_back(std::make_unique<TableRow>());
            table.addView(rows.back().get());
          }
          cells.push_back(std::make_unique<ActingView>(static_cast<int32_t>(i) + 1));
          rows.back()->addView(cells.back().get());
        }
        ActingView& actor = *cells[2];
        actor.act(when, call, [&] {
          rows[destroyed].reset();
          table.removeView(rows[1].get());
          rows[1]->removeView(cells[3].get());
        });
        measureAndLayout(table, 200, 300);
        EXPECT_EQ(actor.hasActed(), when == When::Measure || call == 1);
        EXPECT_EQ(table.getChildCount(), actor.hasActed() ? 1 : 3);
      }
    }
  }
}

TEST(LayoutPass, LetsAChildDestroyTheHelpersOfAConstraintLayout) {
  for (const When when : {When::Measure, When::Layout}) {
    for (int call = 1; call <= 3; ++call) {
      for (size_t destroyed = 0; destroyed < 2; ++destroyed) {
        SCOPED_TRACE(std::to_string(call) + ", " + std::to_string(destroyed));
        Tree<ConstraintLayout> tree({1, 2, 3});
        auto barrier = std::make_unique<Barrier>();
        barrier->setId(5);
        barrier->setReferencedIds({1, 2, 3});
        auto placeholder = std::make_unique<Placeholder>();
        placeholder->setContentId(3);
        tree.root.addView(barrier.get());
        tree.root.addView(placeholder.get());
        ActingView& after = tree.add(6);
        const auto params = paramsFor<ConstraintLayout>(6);
        params->leftToLeft = ConstraintLayout::LayoutParams::kUnset;
        params->startToEnd = 5;
        params->topToBottom = ConstraintLayout::LayoutParams::kUnset;
        params->topToTop = ConstraintLayout::LayoutParams::kParentId;
        after.setLayoutParams(params);

        tree.views[1]->act(when, call, [&] {
          if (destroyed == 0) {
            barrier.reset();
          } else {
            placeholder.reset();
          }
        });
        tree.run();
        tree.root.requestLayout();
        tree.run();
        EXPECT_EQ(after.getHeight(), 30);
      }
    }
  }
}

TEST(LayoutPass, LetsAChildDestroyAPlaceholderAsItIsShown) {
  Tree<ConstraintLayout> tree({1, 2});
  auto placeholder = std::make_unique<Placeholder>();
  placeholder->setContentId(2);
  tree.root.addView(placeholder.get());
  ActingView& content = *tree.views[1];
  content.setVisibility(Visibility::Invisible);
  content.act(When::Visibility, 1, [&] { placeholder.reset(); });
  tree.run();
  EXPECT_TRUE(content.hasActed());
  EXPECT_EQ(tree.root.getChildCount(), 2);
}

TEST(LayoutPass, LetsAChildChangeTheGroupThatHidesIt) {
  for (int action = 0; action < 3; ++action) {
    for (const bool measures : {false, true}) {
      SCOPED_TRACE(std::to_string(action) + (measures ? ", measures" : ""));
      Tree<ConstraintLayout> tree({1, 2, 3});
      auto group = std::make_unique<Group>();
      group->setReferencedIds({1, 2, 3});
      if (measures) group->setVisibility(Visibility::Gone);
      tree.root.addView(group.get());
      tree.views[0]->act(When::Visibility, 1, [&] {
        if (action == 0) group->setReferencedIds({});
        if (action == 1) tree.root.removeView(group.get());
        // Not while its own visibility is being set.
        if (action == 2 && measures) group.reset();
      });
      if (measures) {
        tree.run();
      } else {
        group->setVisibility(Visibility::Gone);
      }
      EXPECT_TRUE(tree.views[0]->hasActed());
      EXPECT_EQ(tree.views[0]->getVisibility(), Visibility::Gone);
    }
  }
}

TEST(LayoutPass, HidesTheViewsOfAGroupAgainAfterOneThrew) {
  Tree<ConstraintLayout> tree({1, 2});
  auto group = std::make_unique<Group>();
  group->setReferencedIds({1, 2});
  tree.root.addView(group.get());
  tree.views[0]->act(When::Visibility, 1, [] { throw std::runtime_error("no"); });
  EXPECT_THROW(group->setVisibility(Visibility::Gone), std::runtime_error);
  group->setVisibility(Visibility::Invisible);
  EXPECT_EQ(tree.views[1]->getVisibility(), Visibility::Invisible);
  group.reset();
}

std::unique_ptr<ConstraintHelper> makeHelper(bool isFlow, const std::vector<int32_t>& ids) {
  std::unique_ptr<ConstraintHelper> helper;
  if (isFlow) {
    helper = std::make_unique<Flow>();
  } else {
    helper = std::make_unique<Barrier>();
  }
  helper->setId(5);
  helper->setReferencedIds(ids);
  return helper;
}

std::shared_ptr<ConstraintLayout::LayoutParams> wrapContent() {
  return std::make_shared<ConstraintLayout::LayoutParams>(
      LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent));
}

// It must not bring along what it was about there.
TEST(LayoutPass, LetsAHelperComeFromALayoutThatIsDone) {
  for (const bool isFlow : {false, true}) {
    SCOPED_TRACE(isFlow);
    Tree<ConstraintLayout> from({1, 2, 3});
    const auto helper = makeHelper(isFlow, {1, 2, 3});
    from.root.addView(helper.get(), -1, wrapContent());
    from.run();

    Tree<ConstraintLayout> tree({1, 2});
    Placeholder placeholder;
    placeholder.setContentId(2);
    tree.root.addView(&placeholder);
    ActingView& content = *tree.views[1];
    content.setVisibility(Visibility::Invisible);
    // After the helpers of the layout have found theirs.
    content.act(When::Visibility, 1, [&] {
      from.root.removeView(helper.get());
      from.views.clear();
      tree.root.addView(helper.get(), -1, wrapContent());
    });
    tree.run();
    EXPECT_TRUE(content.hasActed());
    tree.root.requestLayout();
    tree.run();
    EXPECT_EQ(helper->getParent(), &tree.root);
  }
}

// What a helper was connected to in a layout it has left goes on to be solved. That only looks for
// it as a child is measured that is as wide as a layout whose width is known, and only a standard
// library that checks its iterators sees it go wrong.
void runWithKnownWidth(Tree<ConstraintLayout>& tree) {
  measureAndLayout(tree.root, MeasureSpec::exactly(200), MeasureSpec::atMost(300));
}

TEST(LayoutPass, LetsAHelperThatHasLeftBeDestroyed) {
  for (const bool isFlow : {false, true}) {
    SCOPED_TRACE(isFlow);
    Tree<ConstraintLayout> tree({1, 2, 3});
    auto helper = makeHelper(isFlow, {2, 3});
    tree.root.addView(helper.get(), 0, paramsFor<ConstraintLayout>(1));
    runWithKnownWidth(tree);
    tree.root.removeView(helper.get());
    ActingView& filling = *tree.views[1];
    ASSERT_EQ(filling.getLayoutParams()->width, 0);
    filling.act(When::Measure, 1, [&] { helper.reset(); });
    filling.requestLayout();
    runWithKnownWidth(tree);
    EXPECT_TRUE(filling.hasActed());
    EXPECT_EQ(filling.getWidth(), 200);
  }
}

TEST(LayoutPass, MovesAHelperToALayoutInItsLayout) {
  for (const bool isFlow : {false, true}) {
    SCOPED_TRACE(isFlow);
    Tree<ConstraintLayout> tree({1, 2, 3});
    Tree<ConstraintLayout> inner({8, 9});
    inner.root.setId(4);
    const auto fill = paramsFor<ConstraintLayout>(4);
    ASSERT_EQ(fill->width, 0);
    tree.root.addView(&inner.root, -1, fill);
    const auto helper = makeHelper(isFlow, {2, 3});
    tree.root.addView(helper.get(), 0, paramsFor<ConstraintLayout>(1));
    runWithKnownWidth(tree);

    tree.root.removeView(helper.get());
    helper->setReferencedIds({8, 9});
    inner.root.addView(helper.get(), -1, wrapContent());
    runWithKnownWidth(tree);
    EXPECT_EQ(helper->getParent(), &inner.root);
    EXPECT_EQ(inner.root.getWidth(), 200);
    EXPECT_EQ(inner.views[1]->getHeight(), 45);
  }
}

// The layout around is not done with the helper yet as the one in it takes it.
TEST(LayoutPass, LetsAChildMoveAHelperToALayoutInItsLayout) {
  for (int variant = 0; variant < 48; ++variant) {
    const bool isFlow = variant % 2 == 0;
    const bool fills = variant / 2 % 2 == 0;
    const int32_t index = variant / 4 % 2 == 0 ? 0 : -1;
    // One that is in the flow is measured by it, others as the layout goes through its children.
    const bool hasActor = variant / 8 % 2 == 0;
    const int call = variant / 16 + 1;
    SCOPED_TRACE(std::to_string(call) + ", at " + std::to_string(index) +
                 (isFlow ? ", flow" : ", barrier") + (fills ? ", fills" : "") +
                 (hasActor ? ", with the actor" : ""));
    Tree<ConstraintLayout> tree({1, 2, 3});
    Tree<ConstraintLayout> inner({8, 9});
    inner.root.setId(7);
    tree.root.addView(&inner.root, -1, paramsFor<ConstraintLayout>(7));
    for (const auto& view : inner.views) {
      view->setLayoutParams(std::make_shared<ConstraintLayout::LayoutParams>(
          LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent)));
    }

    Flow flow;
    flow.setOrientation(Flow::Orientation::Vertical);
    flow.setVerticalStyle(Flow::ChainStyle::Packed);
    flow.setVerticalGap(7);
    Barrier barrier;
    barrier.setType(Barrier::Type::Bottom);
    barrier.setMargin(7);
    ConstraintHelper& helper = isFlow ? static_cast<ConstraintHelper&>(flow) : barrier;
    helper.setId(5);
    std::vector<int32_t> ids{2, 3, 8};
    if (hasActor) ids.push_back(1);
    if (isFlow) ids.push_back(9);
    helper.setReferencedIds(ids);
    const auto own = paramsFor<ConstraintLayout>(1);
    own->bottomToBottom = ConstraintLayout::LayoutParams::kParentId;
    own->width = own->height = fills ? 0 : LayoutParams::kWrapContent;
    tree.root.addView(&helper, index, own);
    if (!isFlow) {
      const auto params = std::make_shared<ConstraintLayout::LayoutParams>(
          LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent));
      params->topToBottom = 5;
      inner.views[1]->setLayoutParams(params);
    }

    ActingView& actor = *tree.views[0];
    actor.act(When::Measure, call, [&] {
      tree.root.removeView(&helper);
      inner.root.addView(&helper, -1,
                         std::make_shared<ConstraintLayout::LayoutParams>(
                             LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent)));
    });
    tree.run();
    if (!actor.hasActed()) continue;
    tree.root.requestLayout();
    inner.root.requestLayout();
    tree.run();
    // It still has what was set on it.
    EXPECT_EQ(inner.views[1]->getTop() - inner.views[0]->getBottom(), 7);
    EXPECT_EQ(barrier.getMargin(), 7);
  }
}

// A flow measures those in it by itself, and is measured itself as it does.
TEST(LayoutPass, LetsAChildOfAFlowChangeTheChildren) {
  for (int call = 1; call <= 3; ++call) {
    for (int action = 0; action < 3; ++action) {
      SCOPED_TRACE(std::to_string(call) + ", " + std::to_string(action));
      Tree<ConstraintLayout> tree({1, 2, 3});
      Flow flow;
      flow.setReferencedIds({1, 2, 3});
      flow.setWrapMode(Flow::WrapMode::Chain);
      tree.root.addView(&flow);
      ActingView& actor = *tree.views[1];
      actor.act(When::Measure, call, [&] {
        if (action == 0) tree.root.removeView(&flow);
        if (action == 1) tree.root.removeView(&actor);
        if (action == 2) tree.destroy(tree.views[2].get());
      });
      tree.run();
      tree.root.requestLayout();
      tree.run();
      EXPECT_EQ(tree.views[0]->getHeight(), 5);
    }
  }
}

// It has no place of its own in the running layout() any more, only in the next one.
TYPED_TEST(LayoutPassTest, LaysOutAChildThatIsAddedInALayout) {
  for (size_t of = 0; of < 3; ++of) {
    for (const int32_t index : {0, 1, 2, 3, -1}) {
      SCOPED_TRACE(std::to_string(of) + ", " + std::to_string(index));
      Tree<TypeParam> tree({1, 2, 3});
      ActingView& actor = *tree.views[of];
      actor.act(When::Layout, 1, [&] { tree.add(4, index); });
      tree.run();
      ASSERT_TRUE(actor.hasActed());
      EXPECT_EQ(tree.views[3]->getHeight(), 0);
      tree.run();
      EXPECT_GT(tree.views[3]->getHeight(), 0);
      // It has what it asked for.
      EXPECT_FALSE(tree.root.isLayoutRequested());
      EXPECT_FALSE(tree.views[3]->isLayoutRequested());
    }
  }
}

TEST(LayoutPass, LetsAChildThatHasLeftAFrameGoElsewhere) {
  for (const bool isDestroyed : {false, true}) {
    Tree<FrameLayout> tree({1, 2, 3});
    ViewGroup other;
    ActingView* const gone = tree.views[0].get();
    gone->act(When::Measure, 1, [&] { tree.root.removeView(gone); });
    tree.views[2]->act(When::Measure, 1, [&] {
      if (isDestroyed) return tree.destroy(gone);
      gone->setLayoutParams(std::make_shared<LayoutParams>(1, 1));
      other.addView(gone);
    });
    tree.run();
    EXPECT_EQ(tree.root.getChildCount(), 2);
    if (!isDestroyed) {
      EXPECT_EQ(gone->measureCount, 1);
    }
  }
}

// Belongs to a platform that lays out as it is asked.
class AtOnce : public FrameLayout {
 public:
  bool isReady = true;

  void run() { measureAndLayout(*this, MeasureSpec::atMost(200), MeasureSpec::atMost(300)); }

 protected:
  void onRootLayoutRequested() override {
    if (isReady) run();
  }
};

TYPED_TEST(LayoutPassTest, LetsAChildMoveTheLayoutToATreeThatIsLaidOutAtOnce) {
  const auto size = [] {
    return std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
  };
  for (int call = 1; call <= 2; ++call) {
    for (size_t actor = 0; actor < 3; ++actor) {
      SCOPED_TRACE("measure " + std::to_string(call) + ", child " + std::to_string(actor));
      AtOnce from;
      AtOnce to;
      Tree<TypeParam> tree({1, 2, 3});
      from.isReady = false;
      from.addView(&tree.root, -1, size());
      tree.views[actor]->act(When::Measure, call, [&] {
        from.removeView(&tree.root);
        to.addView(&tree.root, -1, size());
      });
      from.run();
      if (!tree.views[actor]->hasActed()) continue;
      EXPECT_EQ(tree.root.getParent(), &to);
      Tree<TypeParam> fresh({1, 2, 3});
      fresh.run();
      // Its solver cannot begin again meanwhile, so it asks once it is done.
      if (std::is_same_v<TypeParam, ConstraintLayout>) {
        EXPECT_EQ(tree.frames(), fresh.frames());
      }

      tree.root.requestLayout();
      for (const auto& view : tree.views) view->requestLayout();
      to.run();
      EXPECT_EQ(tree.frames(), fresh.frames());
    }
  }
}

TEST(LayoutPass, AddsAViewBeforeALayoutThatChangesTheTree) {
  for (const bool addsElsewhere : {false, true}) {
    SCOPED_TRACE(addsElsewhere);
    AtOnce root;
    ActingView first(1);
    ActingView second(2);
    ActingView added(3);
    ViewGroup other;
    root.addView(&first);
    root.addView(&second);
    root.isReady = false;
    first.requestLayout();
    root.isReady = true;
    first.act(When::Layout, 1, [&] {
      if (!addsElsewhere) return root.removeView(&second);
      if (!added.getParent()) other.addView(&added);
    });
    root.addView(&added, 2);
    EXPECT_TRUE(first.hasActed());
    EXPECT_EQ(added.getParent(), &root);
    EXPECT_EQ(root.indexOfChild(&added), addsElsewhere ? 2 : 1);
    EXPECT_EQ(other.getChildCount(), 0);
    EXPECT_GT(added.getHeight(), 0);
  }
}

// It asks for another layout even if the measure that it was in the middle of fails.
TEST(LayoutPass, MeasuresAConstraintLayoutThatMovedAndThrew) {
  const auto size = [] {
    return std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
  };
  for (size_t actor = 0; actor < 3; ++actor) {
    SCOPED_TRACE(actor);
    AtOnce from;
    AtOnce to;
    Tree<ConstraintLayout> tree({1, 2, 3});
    from.isReady = false;
    from.addView(&tree.root, -1, size());
    tree.views[actor]->act(When::Measure, 1, [&] {
      from.removeView(&tree.root);
      to.addView(&tree.root, -1, size());
      throw std::runtime_error("It fails");
    });
    EXPECT_THROW(from.run(), std::runtime_error);
    Tree<ConstraintLayout> fresh({1, 2, 3});
    fresh.run();
    EXPECT_EQ(tree.frames(), fresh.frames());
  }
}

TEST(LayoutPass, PlacesTheChildrenOfAGridThatIsLaidOutDuringItsLayout) {
  Tree<GridLayout> tree({1, 2, 3});
  tree.views[0]->act(When::Layout, 1, [&] {
    tree.add(4, 0);
    measureAndLayout(tree.root, 200, 300);
  });
  EXPECT_NO_THROW(measureAndLayout(tree.root, 200, 300));
  EXPECT_EQ(tree.root.getChildCount(), 4);
  Tree<GridLayout> fresh({4, 1, 2, 3});
  measureAndLayout(fresh.root, 200, 300);
  EXPECT_EQ(tree.frames(), fresh.frames());
}

// It has the direction already as it comes to the parent, which has the same one.
TEST(LayoutPass, HasTheDirectionOfThePlatformOnceItIsInAParent) {
  const auto size = [](int32_t side) { return std::make_shared<LayoutParams>(side, side); };
  for (const bool isGone : {false, true}) {
    SCOPED_TRACE(isGone);
    ActingView view(1);
    FrameLayout inner;
    FrameLayout group;
    FrameLayout parent;
    inner.addView(&view, -1, size(LayoutParams::kWrapContent));
    group.addView(&inner, -1, size(LayoutParams::kMatchParent));
    measureAndLayout(group, 200, 100);
    EXPECT_EQ(frameOf(view), (Frame{0, 0, 10, 5}));

    group.setInheritedLayoutDirection(LayoutDirection::Rtl);
    if (isGone) group.setVisibility(Visibility::Gone);
    parent.setLayoutDirection(LayoutDirection::Rtl);
    parent.addView(&group, -1, size(LayoutParams::kMatchParent));
    measureAndLayout(parent, 200, 100);
    group.setVisibility(Visibility::Visible);
    measureAndLayout(parent, 200, 100);
    EXPECT_EQ(frameOf(view), (Frame{190, 0, 200, 5}));
  }
}

class Row : public LinearLayout {
 public:
  explicit Row(const std::vector<View*>& views) {
    for (View* view : views) {
      addView(view, -1,
              std::make_shared<LinearLayout::LayoutParams>(
                  LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent)));
    }
  }
  // The first layout asks for itself, as the direction is known then.
  void layOutFirst() {
    measureAndLayout(*this, 200, 100);
    for (int32_t i = 0; i < getChildCount(); ++i) getChildAt(i)->requestLayout();
    requests = 0;
  }
  int requests = 0;

 protected:
  void onRootLayoutRequested() override { ++requests; }
};

// What Android 17 does in each of these.
TEST(LayoutPass, RequestsALayoutAgainAtTheEndOfOne) {
  struct Case {
    std::string name;
    When when;
    // Of those in the row.
    int actor;
    int asking;
    bool isLaidOut;
  };
  const std::vector<Case> cases{
      {"one that has its place", When::Layout, 1, 0, true},
      {"one that comes later", When::Layout, 0, 1, false},
      {"the one that is laid out", When::Layout, 1, 1, false},
      {"in a measure", When::Measure, 1, 0, false},
  };
  for (const Case& each : cases) {
    SCOPED_TRACE(each.name);
    ActingView views[2] = {ActingView(1), ActingView(2)};
    Row row({&views[0], &views[1]});
    row.layOutFirst();
    ActingView& asking = views[each.asking];
    const int32_t before = asking.wantedWidth;
    views[each.actor].act(each.when, 1, [&] {
      asking.wantedWidth = 90;
      asking.requestLayout();
      EXPECT_EQ(row.requests, 0);
    });
    measureAndLayout(row, 200, 100);
    EXPECT_EQ(row.requests, each.isLaidOut ? 1 : 0);
    EXPECT_EQ(asking.getWidth(), before);
    measureAndLayout(row, 200, 100);
    EXPECT_EQ(row.requests, each.isLaidOut ? 1 : 0);
    EXPECT_EQ(asking.getWidth(), each.isLaidOut ? 90 : before);

    asking.requestLayout();
    measureAndLayout(row, 200, 100);
    EXPECT_EQ(asking.getWidth(), 90);
  }
}

TEST(LayoutPass, RequestsNoLayoutForAViewThatHasNoneToWaitFor) {
  for (int action = 0; action < 4; ++action) {
    SCOPED_TRACE(action);
    auto asking = std::make_unique<ActingView>(1);
    ActingView actor(2);
    LinearLayout inner;
    inner.addView(asking.get());
    Row row({&inner, &actor});
    row.layOutFirst();
    actor.act(When::Layout, 1, [&] {
      asking->requestLayout();
      if (action == 0) asking->setVisibility(Visibility::Gone);
      if (action == 1) inner.setVisibility(Visibility::Gone);
      if (action == 2) row.removeView(&inner);
      if (action == 3) {
        asking->layout(0, 0, 10, 5);
        inner.layout(0, 0, 10, 5);
      }
    });
    measureAndLayout(row, 200, 100);
    EXPECT_EQ(row.requests, 0);

    // It is not lost for later.
    inner.setVisibility(Visibility::Visible);
    asking->setVisibility(Visibility::Visible);
    if (action == 2) row.addView(&inner);
    asking->wantedWidth = 90;
    asking->requestLayout();
    measureAndLayout(row, 200, 100);
    EXPECT_EQ(asking->getWidth(), 90);
  }
}

// All of it is measured again then, and nothing in it is left with a request that is never done
// with.
TEST(LayoutPass, HearsOfAViewAfterTheRootGetsItsDirectionMeanwhile) {
  class Root : public Row {
   public:
    using Row::Row;
    std::function<void()> inMeasure, beforeLayout, afterLayout;

   protected:
    void onMeasure(MeasureSpec width, MeasureSpec height) override {
      Row::onMeasure(width, height);
      act(inMeasure);
    }
    void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override {
      act(beforeLayout);
      Row::onLayout(changed, left, top, right, bottom);
      act(afterLayout);
    }

   private:
    static void act(std::function<void()>& action) {
      if (action) std::exchange(action, nullptr)();
    }
  };
  for (const auto when : {&Root::inMeasure, &Root::beforeLayout, &Root::afterLayout}) {
    SCOPED_TRACE(when == &Root::inMeasure ? "measure" : "layout");
    ActingView view(1);
    LinearLayout group;
    const auto params = std::make_shared<LinearLayout::LayoutParams>(
        LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent));
    params->setMarginStart(20);
    group.addView(&view, -1, params);
    Root root({&group});
    group.setLayoutParams(
        std::make_shared<LinearLayout::LayoutParams>(LayoutParams(LayoutParams::kMatchParent, 50)));
    measureAndLayout(root, 200, 100);
    EXPECT_EQ(frameOf(view), (Frame{20, 0, 30, 5}));

    root.*when = [&] { root.setInheritedLayoutDirection(LayoutDirection::Rtl); };
    root.requestLayout();
    root.requests = 0;
    measureAndLayout(root, 200, 100);
    EXPECT_GE(root.requests, 1);
    measureAndLayout(root, 200, 100);
    EXPECT_EQ(frameOf(view), (Frame{170, 0, 180, 5}));

    root.requests = 0;
    view.wantedWidth = 50;
    view.requestLayout();
    EXPECT_EQ(root.requests, 1);
    measureAndLayout(root, 200, 100);
    EXPECT_EQ(frameOf(view), (Frame{130, 0, 180, 5}));
  }
}

TEST(LayoutPass, HearsOfAViewInTheTreeThatOneWentToWhileGone) {
  const auto size = [] {
    return std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
  };
  AtOnce other;
  ActingView asking(1);
  other.addView(&asking, -1, size());
  ActingView moving(2);
  ActingView acting(3);
  Row row({&acting, &moving});
  row.layOutFirst();
  acting.act(When::Layout, 1, [&] {
    moving.setVisibility(Visibility::Gone);
    row.removeView(&moving);
    other.addView(&moving, -1, size());
  });
  measureAndLayout(row, 200, 100);
  EXPECT_TRUE(acting.hasActed());
  asking.wantedWidth = 50;
  asking.requestLayout();
  EXPECT_EQ(asking.getWidth(), 50);
}

TEST(LayoutPass, HearsOfAGroupThatThrowsAsItIsShown) {
  class Throwing : public FrameLayout {
   public:
    std::function<void()> action;

   protected:
    void onVisibilityChanged() override {
      if (action) std::exchange(action, nullptr)();
    }
  };
  ActingView asking(1);
  Throwing group;
  group.addView(
      &asking, -1,
      std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent));
  Row row({&group});
  group.setVisibility(Visibility::Gone);
  row.layOutFirst();
  measureAndLayout(row, 200, 100);
  row.requests = 0;
  group.action = [&] {
    // The platform is not to lay out before the group has done what it does.
    EXPECT_EQ(row.requests, 0);
    throw std::runtime_error("It fails");
  };
  EXPECT_THROW(group.setVisibility(Visibility::Visible), std::runtime_error);
  EXPECT_EQ(group.getVisibility(), Visibility::Visible);
  EXPECT_EQ(row.requests, 1);
  measureAndLayout(row, 200, 100);
  EXPECT_EQ(asking.getWidth(), 10);

  asking.wantedWidth = 90;
  asking.requestLayout();
  EXPECT_EQ(row.requests, 2);
  measureAndLayout(row, 200, 100);
  EXPECT_EQ(asking.getWidth(), 90);
}

TEST(LayoutPass, ForgetsTheRequestOfAViewThatIsDestroyed) {
  auto asking = std::make_unique<ActingView>(1);
  ActingView actor(2);
  Row row({asking.get(), &actor});
  row.layOutFirst();
  actor.act(When::Layout, 1, [&] {
    asking->requestLayout();
    asking.reset();
  });
  measureAndLayout(row, 200, 100);
  row.requestLayout();
  measureAndLayout(row, 200, 100);
  EXPECT_EQ(actor.getLeft(), 0);
}

// Where it is laid out in the same layout, before it was measured.
TEST(LayoutPass, LaysOutAChildThatIsAddedToAGroupThatComesLater) {
  for (const bool isInAnother : {false, true}) {
    SCOPED_TRACE(isInAnother);
    ActingView actor(1);
    ActingView added(2);
    LinearLayout later;
    // Has sizes from another tree, and a view that asked for a new one since.
    LinearLayout group;
    if (isInAnother) {
      group.addView(&added);
      FrameLayout before;
      before.addView(&group);
      measureAndLayout(before, 200, 100);
      measureAndLayout(before, 200, 100);
      before.removeView(&group);
      added.wantedWidth = 90;
      added.requestLayout();
    }
    Row row({&actor, &later});
    row.layOutFirst();
    measureAndLayout(row, 200, 100);
    row.requests = 0;
    actor.act(When::Layout, 1, [&] {
      later.addView(isInAnother ? static_cast<View*>(&group) : &added, -1,
                    std::make_shared<LinearLayout::LayoutParams>(
                        LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent)));
    });
    actor.requestLayout();
    // Or it would have no layout of its own to do.
    later.requestLayout();
    measureAndLayout(row, 200, 100);
    ASSERT_TRUE(actor.hasActed());
    EXPECT_GE(row.requests, 1);
    measureAndLayout(row, 200, 100);
    EXPECT_EQ(added.getWidth(), isInAnother ? 90 : 20);
    EXPECT_EQ(later.getWidth(), isInAnother ? 90 : 20);
  }
}

// A layout that throws leaves it to the next request to tell the platform.
TEST(LayoutPass, KeepsTheRequestsOfALayoutThatThrew) {
  ActingView asking(1);
  ActingView actor(2);
  LinearLayout inner;
  inner.addView(&asking, -1,
                std::make_shared<LinearLayout::LayoutParams>(
                    LayoutParams(LayoutParams::kWrapContent, LayoutParams::kWrapContent)));
  Row row({&inner, &actor});
  row.layOutFirst();
  measureAndLayout(row, 200, 100);
  row.requests = 0;
  actor.act(When::Layout, 1, [&] {
    asking.wantedWidth = 90;
    asking.requestLayout();
    throw std::runtime_error("test");
  });
  actor.requestLayout();
  row.requests = 0;
  EXPECT_THROW(measureAndLayout(row, 200, 100), std::runtime_error);
  EXPECT_EQ(row.requests, 0);
  actor.requestLayout();
  EXPECT_EQ(row.requests, 1);
  measureAndLayout(row, 200, 100);
  EXPECT_EQ(asking.getWidth(), 90);
}

TEST(LayoutPass, HearsOfTheRowsOfATableAfterOneHidesACellAndThrows) {
  for (const bool hides : {false, true}) {
    SCOPED_TRACE(hides ? "hides one" : "throws only");
    ActingView cells[3] = {ActingView(1), ActingView(2), ActingView(3)};
    TableRow rows[3];
    TableLayout table;
    for (int i = 0; i < 3; ++i) {
      rows[i].addView(&cells[i], -1,
                      std::make_shared<TableRow::LayoutParams>(LayoutParams::kWrapContent,
                                                               LayoutParams::kWrapContent));
      table.addView(&rows[i]);
    }
    Row root({&table});
    root.layOutFirst();
    measureAndLayout(root, 200, 200);
    cells[1].act(When::Layout, 1, [&] {
      if (hides) cells[0].setVisibility(Visibility::Gone);
      throw std::runtime_error("test");
    });
    cells[1].requestLayout();
    EXPECT_THROW(measureAndLayout(root, 200, 200), std::runtime_error);
    root.requests = 0;
    cells[2].wantedHeight = 77;
    cells[2].requestLayout();
    EXPECT_EQ(root.requests, 1);
    measureAndLayout(root, 200, 200);
    EXPECT_EQ(cells[2].getHeight(), 77);
  }
}

// Those around it are done by then, and the one that throws comes after them.
TEST(LayoutPass, HearsOfAViewNextToOneThatWasHiddenBeforeAnotherThrew) {
  for (const bool hides : {false, true}) {
    for (const bool laysOutBetween : {false, true}) {
      SCOPED_TRACE(std::string(hides ? "hides one" : "asks for a hidden one") +
                   (laysOutBetween ? ", with a layout between" : ""));
      const auto size =
          std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
      ActingView gone(1);
      ActingView other(2);
      ActingView asking(3);
      ActingView failing(4);
      FrameLayout inner;
      inner.addView(&gone, -1, size);
      inner.addView(&other, -1, size);
      FrameLayout around;
      around.addView(&inner, -1, size);
      around.addView(&asking, -1, size);
      if (!hides) gone.setVisibility(Visibility::Gone);
      Row root({&around, &failing});
      root.layOutFirst();
      measureAndLayout(root, 200, 200);
      asking.act(When::Layout, 1, [&] {
        if (hides) {
          gone.setVisibility(Visibility::Gone);
        } else {
          gone.requestLayout();
        }
      });
      failing.act(When::Layout, 1, [] { throw std::runtime_error("test"); });
      asking.requestLayout();
      failing.requestLayout();
      EXPECT_THROW(measureAndLayout(root, 200, 200), std::runtime_error);
      ASSERT_TRUE(asking.hasActed());
      if (laysOutBetween) measureAndLayout(root, 200, 200);
      root.requests = 0;
      other.wantedHeight = 77;
      other.requestLayout();
      EXPECT_EQ(root.requests, 1);
      measureAndLayout(root, 200, 200);
      EXPECT_EQ(other.getHeight(), 77);
    }
  }
}

TEST(LayoutPass, KeepsTheRequestsOfATreeThatGetsAParent) {
  ActingView asking(1);
  ActingView actor(2);
  Row row({&asking, &actor});
  Row around({});
  row.layOutFirst();
  measureAndLayout(row, 200, 100);
  actor.act(When::Layout, 1, [&] {
    asking.wantedWidth = 90;
    asking.requestLayout();
    around.addView(&row, -1,
                   std::make_shared<LinearLayout::LayoutParams>(
                       LayoutParams(LayoutParams::kMatchParent, LayoutParams::kMatchParent)));
  });
  actor.requestLayout();
  measureAndLayout(row, 200, 100);
  ASSERT_TRUE(actor.hasActed());
  EXPECT_GE(around.requests, 1);
  measureAndLayout(around, 200, 100);
  EXPECT_EQ(asking.getWidth(), 90);

  measureAndLayout(around, 200, 100);
  around.requests = 0;
  asking.wantedWidth = 50;
  asking.requestLayout();
  EXPECT_EQ(around.requests, 1);
  measureAndLayout(around, 200, 100);
  EXPECT_EQ(asking.getWidth(), 50);
}

// As the platform does to have a size for its own layout.
TEST(LayoutPass, TellsOfARequestAtTheEndIfTheRootIsMeasuredMeanwhile) {
  ActingView views[2] = {ActingView(1), ActingView(2)};
  Row row({&views[0], &views[1]});
  row.layOutFirst();
  measureAndLayout(row, 200, 100);
  views[1].act(When::Layout, 1, [&] {
    row.measure(MeasureSpec::unspecified(), MeasureSpec::unspecified());
    views[0].wantedWidth = 90;
    views[0].requestLayout();
    EXPECT_EQ(row.requests, 0);
  });
  views[1].requestLayout();
  row.requests = 0;
  measureAndLayout(row, 200, 100);
  ASSERT_TRUE(views[1].hasActed());
  EXPECT_EQ(row.requests, 1);
  measureAndLayout(row, 200, 100);
  EXPECT_EQ(views[0].getWidth(), 90);
}

// Each root hears of those in its own tree.
TEST(LayoutPass, RequestsALayoutOfATreeInTheLayoutOfAnother) {
  ActingView inside[2] = {ActingView(1), ActingView(2)};
  Row inner({&inside[0], &inside[1]});
  ActingView views[2] = {ActingView(1), ActingView(2)};
  Row outer({&views[0], &views[1]});
  inner.layOutFirst();
  outer.layOutFirst();
  inside[1].act(When::Layout, 1, [&] {
    inside[0].requestLayout();
    views[0].requestLayout();
  });
  views[1].act(When::Layout, 1, [&] {
    measureAndLayout(inner, 200, 100);
    EXPECT_EQ(inner.requests, 1);
    EXPECT_EQ(outer.requests, 0);
  });
  measureAndLayout(outer, 200, 100);
  EXPECT_EQ(inner.requests, 1);
  EXPECT_EQ(outer.requests, 1);
}

std::shared_ptr<LayoutParams> wrap() {
  return std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
}

// A child is added to a group that comes later, and the container of both is hidden or leaves in
// the same layout.
TEST(LayoutPass, KeepsTheRequestOfAChildInAContainerThatIsHiddenOrLeaves) {
  for (int how = 0; how < 4; ++how) {
    SCOPED_TRACE(how);
    ActingView adding(1);
    ActingView hiding(2);
    ActingView added(3);
    FrameLayout later;
    FrameLayout container;
    container.addView(&adding, -1, wrap());
    container.addView(&later, -1, wrap());
    FrameLayout root;
    root.addView(&container, -1, wrap());
    root.addView(&hiding, -1, wrap());
    for (int i = 0; i < 3; ++i) measureAndLayout(root, 200, 100);
    ASSERT_FALSE(root.isLayoutRequested());
    adding.act(When::Layout, 1, [&] {
      later.addView(&added, -1, wrap());
      if (how == 1) container.setVisibility(Visibility::Gone);
    });
    hiding.act(When::Layout, 1, [&] {
      if (how == 2) container.setVisibility(Visibility::Gone);
      if (how == 3) root.removeView(&container);
    });
    adding.requestLayout();
    hiding.requestLayout();
    measureAndLayout(root, 200, 100);
    ASSERT_TRUE(adding.hasActed());
    ASSERT_TRUE(hiding.hasActed());
    measureAndLayout(root, 200, 100);
    if (how == 3) root.addView(&container, 0, wrap());
    container.setVisibility(Visibility::Visible);
    for (int i = 0; i < 3; ++i) measureAndLayout(root, 200, 100);
    EXPECT_EQ(added.getWidth(), 30);
  }
}

// A card with sizes from elsewhere and a new title is added, and a line in it hidden after that.
TEST(LayoutPass, KeepsTheRequestsInAGroupThatIsAddedAndHidesAView) {
  for (int how = 0; how < 3; ++how) {
    SCOPED_TRACE(how);
    ActingView title(1);
    ActingView subtitle(2);
    LinearLayout lines;
    lines.setOrientation(LinearLayout::Orientation::Vertical);
    lines.addView(&title, -1, wrap());
    lines.addView(&subtitle, -1, wrap());
    FrameLayout card;
    card.addView(&lines, -1, wrap());
    FrameLayout before;
    before.addView(&card, -1, wrap());
    for (int i = 0; i < 3; ++i) measureAndLayout(before, 200, 100);
    before.removeView(&card);

    ActingView actor(3);
    FrameLayout later;
    FrameLayout root;
    root.addView(&actor, -1, wrap());
    root.addView(&later, -1, wrap());
    for (int i = 0; i < 3; ++i) measureAndLayout(root, 200, 100);
    title.wantedWidth = 90;
    title.requestLayout();
    if (how == 2) subtitle.setVisibility(Visibility::Gone);
    actor.act(When::Layout, 1, [&] {
      later.addView(&card, -1, wrap());
      if (how == 1) subtitle.setVisibility(Visibility::Gone);
    });
    actor.requestLayout();
    later.requestLayout();
    measureAndLayout(root, 200, 100);
    ASSERT_TRUE(actor.hasActed());
    EXPECT_TRUE(root.isLayoutRequested());
    for (int i = 0; i < 3; ++i) measureAndLayout(root, 200, 100);
    EXPECT_EQ(title.getWidth(), 90);
    EXPECT_EQ(card.getHeight(), how == 0 ? 15 : 5);
  }
}

// The root of a layout in the layout of another gets that one as its parent.
TEST(LayoutPass, LaysOutARootThatIsAddedToTheTreeAround) {
  ActingView inside[2] = {ActingView(1), ActingView(2)};
  Row inner({&inside[0], &inside[1]});
  ActingView views[2] = {ActingView(1), ActingView(2)};
  Row outer({&views[0], &views[1]});
  outer.layOutFirst();
  measureAndLayout(outer, 200, 100);
  inner.layOutFirst();
  inside[1].act(When::Layout, 1, [&] { outer.addView(&inner, -1, wrap()); });
  views[0].act(When::Layout, 1, [&] { measureAndLayout(inner, 200, 100); });
  views[0].requestLayout();
  outer.requests = 0;
  measureAndLayout(outer, 200, 100);
  ASSERT_TRUE(inside[1].hasActed());
  EXPECT_GE(outer.requests, 1);
  for (int i = 0; i < 3; ++i) measureAndLayout(outer, 200, 100);
  EXPECT_EQ(inner.getWidth(), 30);
}

// A child takes itself or one before it out, and those after it still get their places.
TYPED_TEST(LayoutPassTest, LaysOutTheOthersAfterAChildThatLeaves) {
  for (const bool rtl : {false, true}) {
    for (const bool destroys : {false, true}) {
      for (size_t actor = 0; actor < 3; ++actor) {
        for (size_t other = 0; other < 3; ++other) {
          if (destroys && other == actor) continue;
          SCOPED_TRACE((rtl ? "rtl, child " : "child ") + std::to_string(actor) + " to " +
                       std::to_string(other) + (destroys ? ", destroyed" : ""));
          const auto setUp = [&](Tree<TypeParam>& tree) {
            if (rtl) tree.root.setLayoutDirection(LayoutDirection::Rtl);
            if constexpr (std::is_base_of_v<LinearLayout, TypeParam>) {
              tree.root.setDividerSize(3, 3);
              tree.root.setShowDividers(LinearLayout::kShowDividerBeginning |
                                        LinearLayout::kShowDividerMiddle);
            }
          };
          Tree<TypeParam> before({1, 2, 3});
          setUp(before);
          before.run();

          Tree<TypeParam> tree({1, 2, 3});
          setUp(tree);
          ActingView* target = tree.views[other].get();
          tree.views[actor]->act(When::Layout, 1, [&] {
            if (destroys) {
              tree.destroy(target);
            } else {
              tree.root.removeView(target);
            }
          });
          tree.run();

          int left = 0;
          for (const auto& view : tree.views) {
            if (!view->getParent()) continue;
            ++left;
            const size_t index = static_cast<size_t>(view->getId() - 1);
            EXPECT_TRUE(view->hasActed());
            EXPECT_FALSE(view->isLayoutRequested());
            EXPECT_GT(view->getWidth(), 0);
            // One that has its place already leaves the others where they were measured for. The
            // cells of a grid are found again.
            const bool isRow =
                std::is_same_v<TypeParam, LinearLayout> || std::is_same_v<TypeParam, TableRow>;
            const bool isPlaced = rtl && isRow ? other >= actor : other <= actor;
            if (isPlaced && !std::is_same_v<TypeParam, GridLayout>) {
              EXPECT_EQ(frameOf(*view), frameOf(*before.views[index]));
            }
          }
          EXPECT_EQ(left, 2);
        }
      }
    }
  }
}

template <class Layout>
class Root : public Layout {
 public:
  int requests = 0;

 protected:
  void onRootLayoutRequested() override { ++requests; }
};

// A cell or a row is hidden, or the table asked, by one that is laid out before the table or after.
TEST(LayoutPass, HearsOfTheOtherRowsAfterOneAsksForTheTable) {
  for (const bool isBefore : {false, true}) {
    for (int what = 0; what < 3; ++what) {
      SCOPED_TRACE((isBefore ? "before, " : "after, ") + std::to_string(what));
      ActingView cells[3] = {ActingView(1), ActingView(2), ActingView(3)};
      TableRow rows[3];
      TableLayout table;
      for (size_t i = 0; i < 3; ++i) {
        rows[i].addView(&cells[i]);
        table.addView(&rows[i]);
      }
      ActingView actor(4);
      Root<FrameLayout> root;
      root.addView(&table, -1, wrap());
      root.addView(&actor, isBefore ? 0 : -1, wrap());
      for (int i = 0; i < 3; ++i) measureAndLayout(root, 200, 200);
      ASSERT_FALSE(table.isLayoutRequested());

      actor.act(When::Layout, 1, [&] {
        switch (what) {
          case 0: cells[0].setVisibility(Visibility::Gone); break;
          case 1: rows[0].setVisibility(Visibility::Gone); break;
          default: table.requestLayout();
        }
      });
      actor.requestLayout();
      root.requests = 0;
      measureAndLayout(root, 200, 200);
      ASSERT_TRUE(actor.hasActed());
      // The table asks again where it had its place already.
      if (root.requests > 0) measureAndLayout(root, 200, 200);
      EXPECT_FALSE(rows[1].isLayoutRequested());
      root.requests = 0;
      cells[1].wantedWidth = 100;
      cells[1].requestLayout();
      EXPECT_EQ(root.requests, 1);
      measureAndLayout(root, 200, 200);
      EXPECT_EQ(cells[1].getWidth(), 100);
      EXPECT_EQ(cells[2].getWidth(), 100);
    }
  }
}

TEST(LayoutPass, HearsOfTheRowsOfATableThatIsARow) {
  ActingView cells[2] = {ActingView(1), ActingView(2)};
  TableRow rows[2];
  TableLayout inner;
  for (size_t i = 0; i < 2; ++i) {
    rows[i].addView(&cells[i]);
    inner.addView(&rows[i]);
  }
  ActingView actor(3);
  TableRow last;
  last.addView(&actor);
  Root<TableLayout> outer;
  outer.addView(&inner);
  outer.addView(&last);
  for (int i = 0; i < 3; ++i) measureAndLayout(outer, 200, 200);
  actor.act(When::Layout, 1, [&] { cells[0].setVisibility(Visibility::Gone); });
  actor.requestLayout();
  measureAndLayout(outer, 200, 200);
  ASSERT_TRUE(actor.hasActed());
  EXPECT_FALSE(rows[1].isLayoutRequested());
  outer.requests = 0;
  cells[1].wantedHeight = 77;
  cells[1].requestLayout();
  EXPECT_EQ(outer.requests, 1);
  measureAndLayout(outer, 200, 200);
  EXPECT_EQ(cells[1].getHeight(), 77);
}

// Another view of the group was hidden before that.
TEST(LayoutPass, HearsOfAGroupThatIsAddedAgainInItsOwnLayout) {
  ActingView hidden(1);
  ActingView other(2);
  FrameLayout inner;
  inner.addView(&hidden, -1, wrap());
  inner.addView(&other, -1, wrap());
  ActingView actor(3);
  FrameLayout group;
  group.addView(&inner, -1, wrap());
  group.addView(&actor, -1, wrap());
  Root<FrameLayout> root;
  root.addView(&group, -1, wrap());
  for (int i = 0; i < 3; ++i) measureAndLayout(root, 200, 200);
  actor.act(When::Layout, 1, [&] {
    hidden.setVisibility(Visibility::Gone);
    root.removeView(&group);
    root.addView(&group, -1, wrap());
  });
  actor.requestLayout();
  root.requests = 0;
  measureAndLayout(root, 200, 200);
  ASSERT_TRUE(actor.hasActed());
  EXPECT_EQ(root.requests, 1);
  measureAndLayout(root, 200, 200);
  root.requests = 0;
  other.wantedHeight = 77;
  other.requestLayout();
  EXPECT_EQ(root.requests, 1);
  measureAndLayout(root, 200, 200);
  EXPECT_EQ(other.getHeight(), 77);
}

// What is in it changes after that, when it is in no layout that runs.
TEST(LayoutPass, HearsOfAGroupThatGoesElsewhereInItsOwnLayout) {
  for (const bool hasRoot : {false, true}) {
    for (const bool hides : {false, true}) {
      SCOPED_TRACE(std::string(hasRoot ? "to another root" : "to none") +
                   (hides ? ", hides one" : ", one asks"));
      ActingView changed(9);
      ActingView other(2);
      ActingView actor(3);
      FrameLayout inner;
      inner.addView(&changed, -1, wrap());
      inner.addView(&other, -1, wrap());
      Root<FrameLayout> group;
      group.addView(&inner, -1, wrap());
      group.addView(&actor, -1, wrap());
      Root<FrameLayout> root;
      root.addView(&group, -1, wrap());
      Root<FrameLayout> second;
      for (int i = 0; i < 3; ++i) measureAndLayout(root, 200, 200);
      measureAndLayout(second, 200, 200);
      actor.act(When::Layout, 1, [&] {
        root.removeView(&group);
        if (hasRoot) second.addView(&group, -1, wrap());
        if (hides) {
          changed.setVisibility(Visibility::Gone);
        } else {
          changed.wantedHeight = 60;
          changed.requestLayout();
        }
      });
      actor.requestLayout();
      measureAndLayout(root, 200, 200);
      ASSERT_TRUE(actor.hasActed());
      Root<FrameLayout>& top = hasRoot ? second : group;
      // The group is measured alone as it was in the root.
      const MeasureSpec spec = hasRoot ? MeasureSpec::exactly(200) : MeasureSpec::atMost(200);
      measureAndLayout(top, spec, spec);
      EXPECT_EQ(inner.getHeight(), hides ? 10 : 60);
      top.requests = 0;
      other.wantedHeight = 77;
      other.requestLayout();
      EXPECT_EQ(top.requests, 1);
      measureAndLayout(top, spec, spec);
      EXPECT_EQ(other.getHeight(), 77);
    }
  }
}

std::shared_ptr<TableRow::LayoutParams> withSpan(int32_t span) {
  auto params = std::make_shared<TableRow::LayoutParams>();
  params->width = LayoutParams::kWrapContent;
  params->span = span;
  return params;
}

// Its new span is for the next layout.
TEST(LayoutPass, PlacesTheCellsAfterOneThatChangesItsSpan) {
  for (const bool grows : {false, true}) {
    SCOPED_TRACE(grows);
    ActingView cells[3] = {ActingView(1), ActingView(2), ActingView(3)};
    TableRow row;
    row.addView(&cells[0], -1, withSpan(grows ? 1 : 2));
    row.addView(&cells[1], -1, withSpan(1));
    row.addView(&cells[2], -1, withSpan(1));
    int layouts = 0;
    cells[0].act(When::Layout, 1, [&] {
      cells[0].setLayoutParams(withSpan(grows ? 2 : 1));
      cells[0].act(When::Layout, 1, [&] { ++layouts; });
    });
    measureAndLayout(row, 200, 100);
    EXPECT_EQ(layouts, 0);
    EXPECT_EQ(cells[0].getLeft(), 0);
    EXPECT_EQ(cells[1].getLeft(), 10);
    EXPECT_EQ(cells[1].getRight(), 30);
    EXPECT_EQ(cells[2].getLeft(), 30);
    EXPECT_EQ(cells[2].getRight(), 60);
  }
}

// The one that is laid out first changes one after it.
TEST(LayoutPass, PlacesACellThatAnotherGivesNewParams) {
  for (const bool rtl : {false, true}) {
    for (const int32_t span : {1, 2}) {
      SCOPED_TRACE(std::string(rtl ? "rtl, span " : "ltr, span ") + std::to_string(span));
      const auto params = [](int32_t columns) {
        auto made = withSpan(columns);
        made->gravity = gravity::kRight;
        return made;
      };
      ActingView cells[3] = {ActingView(1), ActingView(2), ActingView(3)};
      ActingView below[4] = {ActingView(4), ActingView(5), ActingView(6), ActingView(7)};
      TableRow rows[2];
      TableLayout table;
      if (rtl) table.setLayoutDirection(LayoutDirection::Rtl);
      rows[0].addView(&cells[0]);
      rows[0].addView(&cells[1], -1, params(span));
      rows[0].addView(&cells[2]);
      for (ActingView& cell : below) rows[1].addView(&cell);
      table.addView(&rows[0]);
      table.addView(&rows[1]);
      measureAndLayout(table, 400, 100);
      const Frame before[3] = {frameOf(cells[0]), frameOf(cells[1]), frameOf(cells[2])};
      ActingView& actor = cells[rtl ? 2 : 0];
      actor.act(When::Layout, 1, [&] { cells[1].setLayoutParams(params(3 - span)); });
      actor.requestLayout();
      measureAndLayout(table, 400, 100);
      ASSERT_TRUE(actor.hasActed());
      for (size_t i = 0; i < 3; ++i) EXPECT_EQ(frameOf(cells[i]), before[i]) << i;
    }
  }
}

// It leaves some of its column free.
TEST(LayoutPass, PlacesTheCellsAfterOneWithAGravityThatChanges) {
  enum class Change { Params, Leaves, GoesElsewhere };
  for (const Change change : {Change::Params, Change::Leaves, Change::GoesElsewhere}) {
    SCOPED_TRACE(static_cast<int>(change));
    const auto params = [] {
      auto made = withSpan(1);
      made->gravity = gravity::kLeft;
      return made;
    };
    ActingView cells[2] = {ActingView(1), ActingView(2)};
    ActingView below[2] = {ActingView(10), ActingView(3)};
    TableRow rows[2];
    TableLayout table;
    rows[0].addView(&cells[0], -1, params());
    rows[0].addView(&cells[1]);
    for (ActingView& cell : below) rows[1].addView(&cell);
    table.addView(&rows[0]);
    table.addView(&rows[1]);
    FrameLayout other;
    cells[0].act(When::Layout, 1, [&] {
      if (change == Change::Params) {
        cells[0].setLayoutParams(params());
        return;
      }
      rows[0].removeView(&cells[0]);
      if (change == Change::GoesElsewhere) other.addView(&cells[0], -1, wrap());
    });
    measureAndLayout(table, 300, 100);
    ASSERT_TRUE(cells[0].hasActed());
    EXPECT_EQ(cells[1].getLeft(), 100);
    EXPECT_EQ(below[1].getLeft(), 100);
  }
}

TEST(LayoutPass, PlacesTheCellsAfterOneWithASpanThatLeaves) {
  for (const bool goesElsewhere : {false, true}) {
    SCOPED_TRACE(goesElsewhere);
    ActingView cells[2] = {ActingView(1), ActingView(2)};
    ActingView below[3] = {ActingView(3), ActingView(4), ActingView(5)};
    TableRow rows[2];
    TableLayout table;
    rows[0].addView(&cells[0], -1, withSpan(2));
    rows[0].addView(&cells[1]);
    for (ActingView& cell : below) rows[1].addView(&cell);
    table.addView(&rows[0]);
    table.addView(&rows[1]);
    FrameLayout other;
    cells[0].act(When::Layout, 1, [&] {
      rows[0].removeView(&cells[0]);
      if (goesElsewhere) other.addView(&cells[0], -1, wrap());
    });
    measureAndLayout(table, 300, 100);
    ASSERT_TRUE(cells[0].hasActed());
    EXPECT_EQ(cells[1].getLeft(), below[2].getLeft());
  }
}

// The table gets another size, so its rows are measured for new columns, and a cell asks before its
// row has its place.
TEST(LayoutPass, KeepsTheRequestsOfTheRowsOfATableThatStretchesApart) {
  for (const bool shrinks : {false, true}) {
    SCOPED_TRACE(shrinks ? "shrinks" : "stretches");
    ActingView cells[2] = {ActingView(1), ActingView(2)};
    TableRow rows[2];
    Root<TableLayout> table;
    for (size_t i = 0; i < 2; ++i) {
      cells[i].wantedWidth = shrinks ? 400 : 10;
      rows[i].addView(&cells[i], -1, withSpan(1));
      table.addView(&rows[i]);
    }
    if (shrinks) {
      table.setColumnShrinkable(0, true);
    } else {
      table.setColumnStretchable(0, true);
    }
    for (int i = 0; i < 3; ++i) measureAndLayout(table, 200, 200);
    cells[1].act(When::Layout, 1, [&] { cells[1].requestLayout(); });
    measureAndLayout(table, 250, 200);
    ASSERT_TRUE(cells[1].hasActed());
    table.requests = 0;
    cells[0].wantedHeight = 77;
    cells[0].requestLayout();
    EXPECT_EQ(table.requests, 1);
    measureAndLayout(table, 250, 200);
    EXPECT_EQ(cells[0].getHeight(), 77);
  }
}

// A row takes itself out as the table is laid out, or gets another padding in the layout of one
// after it.
TEST(LayoutPass, KeepsTheRequestsOfTheRowsApart) {
  for (const bool leaves : {false, true}) {
    SCOPED_TRACE(leaves);
    ActingView cells[3] = {ActingView(1), ActingView(2), ActingView(3)};
    TableRow rows[3];
    Root<TableLayout> table;
    for (size_t i = 0; i < 3; ++i) {
      rows[i].addView(&cells[i]);
      table.addView(&rows[i]);
    }
    for (int i = 0; i < 3; ++i) measureAndLayout(table, 200, 200);
    cells[2].act(When::Layout, 1, [&] {
      if (leaves) {
        table.removeView(&rows[2]);
      } else {
        rows[0].setPadding(7, 0, 0, 0);
      }
    });
    cells[2].requestLayout();
    table.requests = 0;
    measureAndLayout(table, 200, 200);
    ASSERT_TRUE(cells[2].hasActed());
    if (!leaves) {
      EXPECT_EQ(table.requests, 1);
      measureAndLayout(table, 200, 200);
      EXPECT_EQ(cells[0].getLeft(), 7);
    }
    EXPECT_FALSE(rows[0].isLayoutRequested());
    EXPECT_FALSE(rows[1].isLayoutRequested());
    table.requests = 0;
    cells[1].requestLayout();
    EXPECT_EQ(table.requests, 1);
  }
}

// As in Android, where a layout that another one asked for has all its requests wait for the next.
TEST(LayoutPass, KeepsTheRequestOfAViewInItsOwnSecondLayout) {
  for (const bool isInGroup : {false, true}) {
    SCOPED_TRACE(isInGroup);
    ActingView first(1), last(2);
    FrameLayout group, lastGroup;
    Root<FrameLayout> root;
    if (isInGroup) group.addView(&first, -1, wrap());
    root.addView(isInGroup ? static_cast<View*>(&group) : &first, -1, wrap());
    lastGroup.addView(&last, -1, wrap());
    root.addView(&lastGroup, -1, wrap());
    for (int i = 0; i < 2; ++i) measureAndLayout(root, 200, 200);

    const auto change = [&] {
      first.wantedWidth += 50;
      first.requestLayout();
    };
    last.act(When::Layout, 1, [&] { first.requestLayout(); });
    last.requestLayout();
    root.requests = 0;
    measureAndLayout(root, 200, 200);
    ASSERT_TRUE(last.hasActed());
    EXPECT_EQ(root.requests, 1);

    first.act(When::Layout, 1, change);
    measureAndLayout(root, 200, 200);
    ASSERT_TRUE(first.hasActed());
    EXPECT_EQ(root.requests, 2);
    EXPECT_EQ(first.getWidth(), 10);

    // That one is a first layout again.
    first.act(When::Layout, 1, change);
    measureAndLayout(root, 200, 200);
    ASSERT_TRUE(first.hasActed());
    EXPECT_EQ(first.getWidth(), 60);
    EXPECT_EQ(root.requests, 2);
    EXPECT_FALSE(root.isLayoutRequested());
  }
}

// The group has a request too and gets its place after that, and is measured twice the next time.
TEST(LayoutPass, KeepsTheSizesOfAParentThatComesLater) {
  constexpr int32_t kMatch = LayoutParams::kMatchParent;
  constexpr int32_t kWrap = LayoutParams::kWrapContent;
  const auto params = [](int32_t width, int32_t height) {
    return std::make_shared<LayoutParams>(width, height);
  };
  ActingView first(2);
  TestView text(20, 10);
  FrameLayout line, group, middle;
  group.addView(&line, -1, params(kMatch, kWrap));
  group.addView(&text, -1, params(kWrap, kWrap));
  middle.addView(&first, -1, params(kWrap, kMatch));
  middle.addView(&group, -1, params(kMatch, kMatch));
  Root<FrameLayout> root;
  root.addView(&middle, -1, wrap());
  for (int i = 0; i < 2; ++i) measureAndLayout(root, 300, 300);
  ASSERT_EQ(line.getWidth(), 20);

  first.act(When::Layout, 1, [&] { line.requestLayout(); });
  first.requestLayout();
  text.requestLayout();
  measureAndLayout(root, 300, 300);
  ASSERT_TRUE(first.hasActed());
  EXPECT_EQ(line.getWidth(), 20);
  middle.requestLayout();
  measureAndLayout(root, 300, 300);
  EXPECT_EQ(line.getWidth(), 20);
}

TEST(LayoutPass, ForgetsTheSizesOfAParentAfterALayoutThatThrew) {
  ActingView text(1), failing(2);
  FrameLayout group;
  group.addView(&text, -1, wrap());
  group.addView(&failing, -1, wrap());
  Root<FrameLayout> root;
  root.addView(&group, -1, wrap());
  measureAndLayout(root, 100, 100);
  failing.act(When::Layout, 1, [] { throw std::runtime_error("no"); });
  failing.requestLayout();
  root.measure(MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_THROW(measureAndLayout(root, 100, 100), std::runtime_error);
  text.wantedWidth = 50;
  text.requestLayout();
  measureAndLayout(root, 100, 100);
  EXPECT_EQ(group.getWidth(), 50);
  root.measure(MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(group.getMeasuredWidth(), 50);
  EXPECT_EQ(root.getMeasuredWidth(), 50);
}

TEST(LayoutPass, ForgetsTheSizesOfAParentThatGotItsPlaceWithNoMeasure) {
  ActingView text(1), adding(1);
  FrameLayout group, outer;
  group.addView(&text, -1, wrap());
  outer.addView(&group, -1, wrap());
  measureAndLayout(outer, 100, 100);
  text.requestLayout();
  outer.measure(MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  Root<FrameLayout> root;
  root.addView(&adding, -1, wrap());
  measureAndLayout(root, 100, 100);
  adding.act(When::Layout, 1, [&] {
    root.addView(&outer, -1, wrap());
    outer.layout(0, 0, 10, 10);
  });
  adding.requestLayout();
  measureAndLayout(root, 100, 100);
  ASSERT_TRUE(adding.hasActed());
  text.wantedWidth = 50;
  text.requestLayout();
  measureAndLayout(root, 100, 100);
  EXPECT_EQ(group.getWidth(), 50);
  root.measure(MeasureSpec::atMost(200), MeasureSpec::atMost(200));
  EXPECT_EQ(group.getMeasuredWidth(), 50);
}

TEST(LayoutPass, HasNoSecondLayoutAfterItWasInAParent) {
  ActingView first(1), last(2);
  Root<FrameLayout> root;
  root.addView(&first, -1, wrap());
  root.addView(&last, -1, wrap());
  measureAndLayout(root, 200, 200);
  last.act(When::Layout, 1, [&] { first.requestLayout(); });
  last.requestLayout();
  measureAndLayout(root, 200, 200);
  ASSERT_TRUE(last.hasActed());
  Root<FrameLayout> outer;
  outer.addView(&root, -1, wrap());
  for (int i = 0; i < 2; ++i) measureAndLayout(outer, 200, 200);
  outer.removeView(&root);
  first.act(When::Layout, 1, [&] { first.requestLayout(); });
  first.requestLayout();
  root.requests = 0;
  measureAndLayout(root, 200, 200);
  ASSERT_TRUE(first.hasActed());
  EXPECT_EQ(root.requests, 0);
}

TEST(LayoutPass, KeepsTheRequestOfASecondLayoutThatThrew) {
  ActingView first(1), last(2);
  FrameLayout group;
  group.addView(&first, -1, wrap());
  Root<FrameLayout> root;
  root.addView(&group, -1, wrap());
  root.addView(&last, -1, wrap());
  measureAndLayout(root, 200, 200);
  last.act(When::Layout, 1, [&] { first.requestLayout(); });
  last.requestLayout();
  measureAndLayout(root, 200, 200);
  ASSERT_TRUE(last.hasActed());
  first.act(When::Layout, 1, [&] {
    first.wantedWidth = 50;
    first.requestLayout();
  });
  last.act(When::Layout, 1, [] { throw std::runtime_error("no"); });
  last.requestLayout();
  EXPECT_THROW(measureAndLayout(root, 200, 200), std::runtime_error);
  last.requestLayout();
  for (int i = 0; i < 2; ++i) measureAndLayout(root, 200, 200);
  EXPECT_EQ(first.getWidth(), 50);
}

// The group is done by then and has the request, while the view in it has none any more.
TEST(LayoutPass, KeepsTheRequestOfAViewThatIsLaidOutAgainInASecondLayout) {
  ActingView first(1), last(2);
  FrameLayout group;
  group.addView(&first, -1, wrap());
  Root<FrameLayout> root;
  root.addView(&group, -1, wrap());
  root.addView(&last, -1, wrap());
  measureAndLayout(root, 200, 200);
  last.act(When::Layout, 1, [&] { first.requestLayout(); });
  last.requestLayout();
  measureAndLayout(root, 200, 200);
  ASSERT_TRUE(last.hasActed());
  last.act(When::Layout, 1, [&] {
    first.wantedWidth = 50;
    first.requestLayout();
    first.layout(0, 0, 10, 5);
  });
  last.requestLayout();
  root.requests = 0;
  measureAndLayout(root, 200, 200);
  ASSERT_TRUE(last.hasActed());
  EXPECT_EQ(root.requests, 1);
  measureAndLayout(root, 200, 200);
  EXPECT_EQ(first.getWidth(), 50);
}

// The group has no request any more then, but the one around it has.
TEST(LayoutPass, HearsOfAViewInAGroupThatIsLaidOutAgain) {
  ActingView first(1), last(2);
  FrameLayout group, outer;
  group.addView(&first, -1, wrap());
  outer.addView(&group, -1, wrap());
  Root<FrameLayout> root;
  root.addView(&outer, -1, wrap());
  root.addView(&last, -1, wrap());
  measureAndLayout(root, 200, 200);
  last.act(When::Layout, 1, [&] {
    first.wantedWidth = 50;
    first.requestLayout();
    group.layout(0, 0, 10, 5);
    ASSERT_FALSE(group.isLayoutRequested());
    ASSERT_TRUE(outer.isLayoutRequested());
  });
  last.requestLayout();
  root.requests = 0;
  measureAndLayout(root, 200, 200);
  ASSERT_TRUE(last.hasActed());
  EXPECT_EQ(root.requests, 1);
  measureAndLayout(root, 200, 200);
  EXPECT_EQ(first.getWidth(), 50);
  root.requests = 0;
  first.requestLayout();
  EXPECT_EQ(root.requests, 1);
}

// It has what it asked for, but those around it still have the request.
TEST(LayoutPass, HearsOfAViewThatIsLaidOutAgainItself) {
  for (const bool isGroup : {false, true}) {
    SCOPED_TRACE(isGroup);
    ActingView first(1), last(2);
    FrameLayout group, outer;
    group.addView(&first, -1, wrap());
    outer.addView(&group, -1, wrap());
    Root<FrameLayout> root;
    root.addView(&outer, -1, wrap());
    root.addView(&last, -1, wrap());
    measureAndLayout(root, 200, 200);
    last.act(When::Layout, 1, [&] {
      View& view = isGroup ? static_cast<View&>(group) : first;
      view.requestLayout();
      view.layout(0, 0, 10, 5);
      ASSERT_FALSE(view.isLayoutRequested());
      ASSERT_TRUE(outer.isLayoutRequested());
    });
    last.requestLayout();
    root.requests = 0;
    measureAndLayout(root, 200, 200);
    ASSERT_TRUE(last.hasActed());
    EXPECT_EQ(root.requests, 0);
    first.wantedWidth = 50;
    first.requestLayout();
    EXPECT_EQ(root.requests, 1);
    measureAndLayout(root, 200, 200);
    EXPECT_EQ(first.getWidth(), 50);
  }
}

// Those around it still have the request here too, with nothing to ask them again.
TEST(LayoutPass, HearsOfTheViewsNextToOneThatIsHiddenAndLaidOut) {
  for (const bool isSecond : {false, true}) {
    SCOPED_TRACE(isSecond);
    ActingView first(1), other(1), last(2);
    FrameLayout group, outer;
    group.addView(&first, -1, wrap());
    group.addView(&other, -1, wrap());
    outer.addView(&group, -1, wrap());
    Root<FrameLayout> root;
    root.addView(&outer, -1, wrap());
    root.addView(&last, -1, wrap());
    measureAndLayout(root, 200, 200);
    if (isSecond) {
      last.act(When::Layout, 1, [&] { first.requestLayout(); });
      last.requestLayout();
      measureAndLayout(root, 200, 200);
      ASSERT_TRUE(last.hasActed());
    }
    last.act(When::Layout, 1, [&] {
      first.setVisibility(Visibility::Gone);
      first.layout(0, 0, 0, 0);
      ASSERT_FALSE(first.isLayoutRequested());
      ASSERT_TRUE(outer.isLayoutRequested());
    });
    last.requestLayout();
    measureAndLayout(root, 200, 200);
    ASSERT_TRUE(last.hasActed());
    other.wantedWidth = 50;
    root.requests = 0;
    other.requestLayout();
    EXPECT_EQ(root.requests, 1);
    measureAndLayout(root, 200, 200);
    EXPECT_EQ(other.getWidth(), 50);
  }
}

// The one around both has no request any more, and would keep the next layout from them. The same
// if the view is hidden then, and another one next to it asks later.
TEST(LayoutPass, HearsOfAViewThatIsLaidOutAgainItselfBeforeAnotherThrows) {
  for (const bool isHidden : {false, true}) {
    SCOPED_TRACE(isHidden);
    // Of one size, so that those around them keep theirs.
    ActingView first(1), other(1), last(2);
    FrameLayout group, outer, around;
    group.addView(&first, -1, wrap());
    group.addView(&other, -1, wrap());
    outer.addView(&group, -1, wrap());
    around.addView(&outer, -1, wrap());
    Root<FrameLayout> root;
    root.addView(&around, -1, wrap());
    root.addView(&last, -1, wrap());
    measureAndLayout(root, 200, 200);
    last.act(When::Layout, 1, [&] {
      if (isHidden) {
        first.setVisibility(Visibility::Gone);
      } else {
        first.requestLayout();
      }
      first.layout(0, 0, 10, 5);
      around.layout(0, 0, 10, 5);
      ASSERT_FALSE(around.isLayoutRequested());
      ASSERT_TRUE(outer.isLayoutRequested());
      throw std::runtime_error("no layout");
    });
    last.requestLayout();
    EXPECT_THROW(measureAndLayout(root, 200, 200), std::runtime_error);
    ASSERT_TRUE(last.hasActed());
    measureAndLayout(root, 200, 200);
    ActingView& asking = isHidden ? other : first;
    asking.wantedWidth = 50;
    root.requests = 0;
    asking.requestLayout();
    EXPECT_EQ(root.requests, 1);
    measureAndLayout(root, 200, 200);
    EXPECT_EQ(asking.getWidth(), 50);
  }
}

// Its parent took the size of the group from before, and measures it only as it gets its place. The
// rest of the parent was shared out without the view.
TEST(LayoutPass, SharesTheRoomAgainAfterOneIsAddedToAGroupWithASizeFromItsCache) {
  for (const bool isHiddenBefore : {false, true}) {
    SCOPED_TRACE(isHiddenBefore);
    ActingView starter(1), hidden(2), last(3), added(4);
    hidden.wantedHeight = 0;
    added.wantedHeight = 40;
    LinearLayout column;
    column.setOrientation(LinearLayout::Orientation::Vertical);
    FrameLayout above, below;
    below.addView(&hidden, -1, wrap());
    for (FrameLayout* each : {&above, &below}) {
      column.addView(each, -1,
                     std::make_shared<LinearLayout::LayoutParams>(LayoutParams::kMatchParent,
                                                                  LayoutParams::kWrapContent, 1.f));
    }
    Root<FrameLayout> root;
    root.addView(&starter, -1, wrap());
    root.addView(&column, -1, std::make_shared<LayoutParams>(100, 100));
    root.addView(&last, -1, wrap());
    const auto settle = [&] {
      for (int i = 0; root.requests > 0 && i < 5; ++i) {
        root.requests = 0;
        measureAndLayout(root, 200, 200);
      }
    };
    settle();
    if (isHiddenBefore) {
      last.act(When::Layout, 1, [&] { hidden.setVisibility(Visibility::Gone); });
      last.requestLayout();
      settle();
      ASSERT_TRUE(last.hasActed());
      root.measure(MeasureSpec::unspecified(), MeasureSpec::unspecified());
    } else {
      column.requestLayout();
      settle();
      column.requestLayout();
    }
    starter.act(When::Layout, 1, [&] { above.addView(&added, -1, wrap()); });
    starter.requestLayout();
    settle();
    ASSERT_TRUE(starter.hasActed());
    EXPECT_EQ(added.getHeight(), 40);
    EXPECT_EQ(above.getHeight(), 70);
    EXPECT_EQ(below.getHeight(), 30);
    EXPECT_EQ(root.requests, 0);
  }
}

// A grid measures a view that fills its cells once more as that gets its place.
TEST(LayoutPass, SharesTheRoomAgainAfterOneIsAddedToTheCellsOfAGrid) {
  for (const bool isMeasured : {false, true}) {
    for (const int32_t gravity : {0, gravity::kFillHorizontal, gravity::kFillVertical}) {
      SCOPED_TRACE(testing::Message() << isMeasured << ", " << gravity);
      ActingView starter(1), added(4);
      added.wantedHeight = 40;
      LinearLayout column;
      column.setOrientation(LinearLayout::Orientation::Vertical);
      GridLayout above;
      above.setColumnCount(1);
      FrameLayout below;
      for (ViewGroup* each : {static_cast<ViewGroup*>(&above), static_cast<ViewGroup*>(&below)}) {
        column.addView(each, -1,
                       std::make_shared<LinearLayout::LayoutParams>(
                           LayoutParams::kMatchParent, LayoutParams::kWrapContent, 1.f));
      }
      Root<FrameLayout> root;
      root.addView(&starter, -1, wrap());
      root.addView(&column, -1, std::make_shared<LayoutParams>(100, 100));
      const auto settle = [&] {
        for (int i = 0; root.requests > 0 && i < 5; ++i) {
          root.requests = 0;
          measureAndLayout(root, 200, 200);
        }
      };
      settle();
      column.requestLayout();
      settle();
      // It has its size from its cache if it does not ask itself.
      column.requestLayout();
      if (isMeasured) above.requestLayout();
      starter.act(When::Layout, 1, [&] {
        const auto params = std::make_shared<GridLayout::LayoutParams>(LayoutParams::kWrapContent,
                                                                       LayoutParams::kWrapContent);
        if (gravity) params->setGravity(gravity);
        above.addView(&added, -1, params);
      });
      starter.requestLayout();
      settle();
      ASSERT_TRUE(starter.hasActed());
      EXPECT_EQ(above.getHeight(), 70);
      EXPECT_EQ(below.getHeight(), 30);
      EXPECT_EQ(added.getWidth(), gravity == gravity::kFillHorizontal ? 100 : 40);
      EXPECT_EQ(added.getHeight(), gravity == gravity::kFillVertical ? 70 : 40);
      EXPECT_EQ(root.requests, 0);
    }
  }
}

// Takes the views in it out and adds them again each time it is measured.
class Rebuilder : public FrameLayout {
 public:
 protected:
  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override {
    std::vector<View*> children;
    for (int32_t i = 0; i < getChildCount(); ++i) children.push_back(getChildAt(i));
    for (View* child : children) {
      removeView(child);
      addView(child, -1, wrap());
    }
    FrameLayout::onMeasure(widthSpec, heightSpec);
  }
};

// In each layout one of the columns has its size from its cache, and so its group is measured as it
// gets its place. What it adds then would ask for the next one, where the other column has.
TEST(LayoutPass, IsDoneWithGroupsThatAddAViewEachTimeTheyAreMeasured) {
  for (const bool isInGrid : {false, true}) {
    SCOPED_TRACE(isInGrid);
    TestView firstChild(10, 10), secondChild(10, 10);
    Rebuilder first, second;
    first.addView(&firstChild, -1, wrap());
    second.addView(&secondChild, -1, wrap());
    LinearLayout columns[2], row;
    GridLayout grids[2];
    Root<FrameLayout> root;
    for (const int i : {0, 1}) {
      columns[i].setOrientation(LinearLayout::Orientation::Vertical);
      Rebuilder& group = i == 0 ? first : second;
      const auto params = std::make_shared<LinearLayout::LayoutParams>(
          LayoutParams::kMatchParent, LayoutParams::kWrapContent, 1.f);
      if (isInGrid) {
        const auto fill = std::make_shared<GridLayout::LayoutParams>(LayoutParams::kWrapContent,
                                                                     LayoutParams::kWrapContent);
        fill->setGravity(gravity::kFill);
        grids[i].addView(&group, -1, fill);
        columns[i].addView(&grids[i], -1, params);
      } else {
        columns[i].addView(&group, -1, params);
      }
      row.addView(&columns[i], -1,
                  std::make_shared<LinearLayout::LayoutParams>(LayoutParams::kWrapContent,
                                                               LayoutParams::kMatchParent, 1.f));
    }
    root.addView(
        &row, -1,
        std::make_shared<LayoutParams>(LayoutParams::kMatchParent, LayoutParams::kMatchParent));
    const auto countLayouts = [&] {
      int count = 0;
      for (; root.requests > 0 && count < 10; ++count) {
        root.requests = 0;
        measureAndLayout(root, 200, 200);
      }
      return count;
    };
    EXPECT_EQ(countLayouts(), 1);
    first.requestLayout();
    EXPECT_EQ(countLayouts(), 1);
    second.requestLayout();
    EXPECT_EQ(countLayouts(), 1);
  }
}

// It was new before its group was measured late.
TEST(LayoutPass, MeasuresAViewThatIsAddedAgainByAGroupWithASizeFromItsCache) {
  for (const bool isEmpty : {true, false}) {
    SCOPED_TRACE(isEmpty);
    ActingView starter(1), former(2), added(3);
    Rebuilder group;
    if (!isEmpty) group.addView(&former, -1, wrap());
    Root<FrameLayout> root;
    root.addView(&starter, -1, wrap());
    root.addView(
        &group, -1,
        std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kMatchParent));
    measureAndLayout(root, 160, 160);
    root.measure(MeasureSpec::unspecified(), MeasureSpec::unspecified());
    starter.act(When::Layout, 1, [&] { group.addView(&added, -1, wrap()); });
    root.requests = 0;
    starter.requestLayout();
    int count = 0;
    for (; root.requests > 0 && count < 10; ++count) {
      root.requests = 0;
      measureAndLayout(root, 160, 160);
    }
    ASSERT_TRUE(starter.hasActed());
    EXPECT_EQ(count, 2);
    EXPECT_EQ(group.getWidth(), 30);
    EXPECT_EQ(added.getWidth(), 30);
  }
}

// It waits since before the layout, in one that was gone, and does not ask again itself.
TEST(LayoutPass, MeasuresAViewThatIsShownAsAnotherIsHidden) {
  for (const bool isLaidOut : {false, true}) {
    SCOPED_TRACE(isLaidOut);
    ActingView inner(1), text(2), last(3);
    FrameLayout group, middle, hidden;
    group.addView(&inner, -1, wrap());
    middle.addView(&group, -1, wrap());
    middle.addView(&text, -1, wrap());
    hidden.addView(&middle, -1, wrap());
    Root<FrameLayout> root;
    root.addView(&hidden, -1, wrap());
    root.addView(&last, -1, wrap());
    measureAndLayout(root, 200, 200);
    hidden.setVisibility(Visibility::Gone);
    measureAndLayout(root, 200, 200);
    text.wantedWidth = 50;
    text.requestLayout();
    last.act(When::Layout, 1, [&] {
      inner.setVisibility(Visibility::Gone);
      if (isLaidOut) group.layout(0, 0, 10, 10);
      hidden.setVisibility(Visibility::Visible);
    });
    last.requestLayout();
    measureAndLayout(root, 200, 200);
    ASSERT_TRUE(last.hasActed());
    measureAndLayout(root, 200, 200);
    EXPECT_EQ(text.getWidth(), 50);
  }
}

// Its own platform view has not heard of the request that the group left with.
TEST(LayoutPass, HearsOfAGroupThatLeftWithARequest) {
  ActingView child(1);
  Root<FrameLayout> group;
  group.addView(&child, -1, wrap());
  FrameLayout outer;
  outer.addView(&group, -1, wrap());
  measureAndLayout(outer, 100, 100);
  child.requestLayout();
  ASSERT_TRUE(group.isLayoutRequested());
  outer.removeView(&group);
  group.requests = 0;
  child.requestLayout();
  EXPECT_EQ(group.requests, 1);
  child.requestLayout();
  EXPECT_EQ(group.requests, 1);
}

}  // namespace
}  // namespace hydroid::view
