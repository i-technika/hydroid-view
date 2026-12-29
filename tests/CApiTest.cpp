#include <gtest/gtest.h>

#include <functional>
#include <string>
#include <utility>

#include "hydroid/view/MeasureSpec.h"
#include "hydroid_view.h"

using hydroid::view::MeasureSpec;

TEST(CApi, HasTheVersionOfTheProject) {
  EXPECT_STREQ(hydroid_view_version(), HYDROID_VIEW_PROJECT_VERSION);
}

TEST(CApi, HasTheSpecsOfTheCore) {
  const int32_t spec = hydroid_view_measure_spec_make(7, HYDROID_VIEW_MEASURE_AT_MOST);
  EXPECT_EQ(spec, MeasureSpec::atMost(7).bits());
  EXPECT_EQ(hydroid_view_measure_spec_mode(spec), HYDROID_VIEW_MEASURE_AT_MOST);
  EXPECT_EQ(hydroid_view_measure_spec_size(spec), 7);
  EXPECT_EQ(hydroid_view_resolve_size_and_state(9, spec, 0),
            7 | hydroid::view::kMeasuredStateTooSmall);
  EXPECT_EQ(hydroid_view_resolve_size_and_state(5, spec, hydroid::view::kMeasuredStateTooSmall),
            5 | hydroid::view::kMeasuredStateTooSmall);
  EXPECT_EQ(hydroid_view_get_default_size(3, spec), 7);
}

namespace {

// Asks for what it is given, and tells what it was asked.
struct Host {
  explicit Host(hydroid_view_kind kind) {
    hydroid_view_callbacks callbacks{};
    callbacks.on_measure = [](void* self, int32_t width, int32_t height) {
      auto& host = *static_cast<Host*>(self);
      ++host.measures;
      if (host.wantedWidth < 0) {
        hydroid_view_base_on_measure(host.view, width, height);
      } else {
        hydroid_view_set_measured_dimension(
            host.view, hydroid_view_resolve_size_and_state(host.wantedWidth, width, 0),
            hydroid_view_resolve_size_and_state(host.wantedHeight, height, 0));
      }
    };
    callbacks.on_layout = [](void* self, bool changed, int32_t left, int32_t top, int32_t right,
                             int32_t bottom) {
      auto& host = *static_cast<Host*>(self);
      ++host.layouts;
      hydroid_view_base_on_layout(host.view, changed, left, top, right, bottom);
    };
    callbacks.on_size_changed = [](void* self, int32_t width, int32_t height, int32_t, int32_t) {
      static_cast<Host*>(self)->size = {width, height};
    };
    callbacks.get_baseline = [](void* self) {
      auto& host = *static_cast<Host*>(self);
      return host.baseline < 0 ? hydroid_view_base_get_baseline(host.view) : host.baseline;
    };
    callbacks.on_visibility_changed = [](void* self) {
      ++static_cast<Host*>(self)->visibilityChanges;
    };
    callbacks.on_frame_changed = [](void* self) { ++static_cast<Host*>(self)->frames; };
    callbacks.on_root_layout_requested = [](void* self) { ++static_cast<Host*>(self)->requests; };
    view = hydroid_view_create(kind, &callbacks, this);
  }
  Host(const Host&) = delete;
  Host& operator=(const Host&) = delete;
  ~Host() { hydroid_view_destroy(view); }

  hydroid_view* view;
  int32_t wantedWidth = -1;
  int32_t wantedHeight = -1;
  int32_t baseline = -1;
  int measures = 0;
  int layouts = 0;
  int frames = 0;
  int requests = 0;
  int visibilityChanges = 0;
  std::pair<int32_t, int32_t> size;
};

int32_t exactly(int32_t size) {
  return hydroid_view_measure_spec_make(size, HYDROID_VIEW_MEASURE_EXACTLY);
}

}  // namespace

TEST(CApi, LaysOutViewsOfThePlatform) {
  Host row(HYDROID_VIEW_KIND_LINEAR_LAYOUT);
  Host a(HYDROID_VIEW_KIND_VIEW);
  Host b(HYDROID_VIEW_KIND_VIEW);
  a.wantedWidth = b.wantedWidth = 10;
  a.wantedHeight = b.wantedHeight = 20;
  a.baseline = 15;
  b.baseline = 5;
  hydroid_view_set_padding(row.view, 1, 2, 3, 4);
  hydroid_view_group_add(row.view, b.view, -1);
  hydroid_view_group_add(row.view, a.view, 0);
  EXPECT_GT(row.requests, 0);

  hydroid_view_measure(row.view, exactly(100), exactly(50));
  hydroid_view_layout(row.view, 0, 0, 100, 50);
  EXPECT_EQ(row.measures, 1);
  EXPECT_EQ(row.layouts, 1);
  EXPECT_EQ(row.size, std::make_pair(100, 50));
  EXPECT_EQ(row.frames, 1);
  EXPECT_EQ(a.frames, 1);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_LEFT), 1);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_TOP), 2);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_LEFT), 11);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_TOP), 12);
  EXPECT_EQ(hydroid_view_get_baseline(row.view), -1);

  row.requests = a.requests = 0;
  hydroid_view_request_layout(a.view);
  EXPECT_EQ(row.requests, 1);
  EXPECT_EQ(hydroid_view_get_int(row.view, HYDROID_VIEW_LAYOUT_REQUESTED), 1);
  hydroid_view_group_remove(row.view, a.view);
  hydroid_view_request_layout(a.view);
  EXPECT_EQ(a.requests, 1);
}

TEST(CApi, HasTheLayoutParamsOfTheParent) {
  Host group(HYDROID_VIEW_KIND_FRAME_LAYOUT);
  Host child(HYDROID_VIEW_KIND_VIEW);
  EXPECT_EQ(hydroid_view_get_layout_params(child.view), nullptr);

  hydroid_view_layout_params* linear = hydroid_view_params_create(HYDROID_VIEW_PARAMS_LINEAR, 5, 6);
  hydroid_view_params_set_float(linear, HYDROID_VIEW_PARAMS_WEIGHT, 1.5f);
  EXPECT_EQ(hydroid_view_params_get_float(linear, HYDROID_VIEW_PARAMS_WEIGHT), 1.5f);
  hydroid_view_params_set_int(linear, HYDROID_VIEW_PARAMS_MARGIN_START, 7);
  EXPECT_FALSE(hydroid_view_group_check_params(group.view, linear));
  hydroid_view_set_layout_params(child.view, linear);
  hydroid_view_group_add(group.view, child.view, -1);

  hydroid_view_layout_params* frame = hydroid_view_get_layout_params(child.view);
  EXPECT_EQ(hydroid_view_params_get_kind(linear), HYDROID_VIEW_PARAMS_LINEAR);
  EXPECT_EQ(hydroid_view_params_get_kind(frame), HYDROID_VIEW_PARAMS_FRAME);
  EXPECT_FALSE(hydroid_view_params_same(linear, frame));
  EXPECT_EQ(hydroid_view_params_get_int(frame, HYDROID_VIEW_PARAMS_WIDTH), 5);
  EXPECT_EQ(hydroid_view_params_get_int(frame, HYDROID_VIEW_PARAMS_LEFT_MARGIN), 7);

  // Its start margin is still set, and that of the end is 0 then.
  hydroid_view_params_set_margins(frame, 1, 2, 3, 4);
  EXPECT_EQ(hydroid_view_params_get_int(frame, HYDROID_VIEW_PARAMS_RIGHT_MARGIN), 3);
  hydroid_view_set_layout_params(child.view, frame);
  EXPECT_EQ(hydroid_view_params_get_int(frame, HYDROID_VIEW_PARAMS_LEFT_MARGIN), 7);
  EXPECT_EQ(hydroid_view_params_get_int(frame, HYDROID_VIEW_PARAMS_TOP_MARGIN), 2);
  EXPECT_EQ(hydroid_view_params_get_int(frame, HYDROID_VIEW_PARAMS_RIGHT_MARGIN), 0);
  EXPECT_EQ(hydroid_view_params_get_int(frame, HYDROID_VIEW_PARAMS_BOTTOM_MARGIN), 4);
  hydroid_view_params_set_margins(frame, 0, 0, 0, 0);

  hydroid_view_params_set_int(frame, HYDROID_VIEW_PARAMS_GRAVITY, 0x55);
  hydroid_view_set_layout_params(child.view, frame);
  hydroid_view_layout_params* again = hydroid_view_get_layout_params(child.view);
  EXPECT_TRUE(hydroid_view_params_same(again, frame));

  child.wantedWidth = child.wantedHeight = 1;
  hydroid_view_measure(group.view, exactly(50), exactly(40));
  hydroid_view_layout(group.view, 0, 0, 50, 40);
  EXPECT_EQ(hydroid_view_get_int(child.view, HYDROID_VIEW_RIGHT), 50);
  EXPECT_EQ(hydroid_view_get_int(child.view, HYDROID_VIEW_TOP), 34);

  for (hydroid_view_layout_params* params : {linear, frame, again}) {
    hydroid_view_params_destroy(params);
  }
}

TEST(CApi, GivesBackTheAttributesSet) {
  Host linear(HYDROID_VIEW_KIND_LINEAR_LAYOUT);
  Host frame(HYDROID_VIEW_KIND_FRAME_LAYOUT);
  for (const hydroid_view_attr attr :
       {HYDROID_VIEW_MINIMUM_WIDTH, HYDROID_VIEW_MINIMUM_HEIGHT, HYDROID_VIEW_RAW_LAYOUT_DIRECTION,
        HYDROID_VIEW_LINEAR_ORIENTATION, HYDROID_VIEW_LINEAR_GRAVITY,
        HYDROID_VIEW_LINEAR_BASELINE_ALIGNED, HYDROID_VIEW_LINEAR_MEASURE_WITH_LARGEST_CHILD,
        HYDROID_VIEW_LINEAR_SHOW_DIVIDERS}) {
    const int32_t value = hydroid_view_get_int(linear.view, attr) == 1 ? 0 : 1;
    hydroid_view_set_int(linear.view, attr, value);
    if (attr != HYDROID_VIEW_LINEAR_GRAVITY) {
      EXPECT_EQ(hydroid_view_get_int(linear.view, attr), value) << attr;
    }
  }
  // As in Android, one with no horizontal or vertical part gets START or TOP for it.
  EXPECT_EQ(hydroid_view_get_int(linear.view, HYDROID_VIEW_LINEAR_GRAVITY), 0x31);
  EXPECT_EQ(hydroid_view_get_int(linear.view, HYDROID_VIEW_LAYOUT_DIRECTION), 1);
  hydroid_view_set_int(linear.view, HYDROID_VIEW_VISIBILITY, 8);
  EXPECT_EQ(hydroid_view_get_int(linear.view, HYDROID_VIEW_VISIBILITY), 8);
  hydroid_view_set_float(linear.view, HYDROID_VIEW_LINEAR_WEIGHT_SUM, 2.5f);
  EXPECT_EQ(hydroid_view_get_float(linear.view, HYDROID_VIEW_LINEAR_WEIGHT_SUM), 2.5f);
  hydroid_view_set_int(frame.view, HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN, 1);
  EXPECT_EQ(hydroid_view_get_int(frame.view, HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN), 1);

  hydroid_view_set_padding_relative(linear.view, 1, 2, 3, 4);
  EXPECT_EQ(hydroid_view_get_int(linear.view, HYDROID_VIEW_PADDING_LEFT), 3);
  EXPECT_EQ(hydroid_view_get_int(linear.view, HYDROID_VIEW_PADDING_TOP), 2);
  EXPECT_EQ(hydroid_view_get_int(linear.view, HYDROID_VIEW_PADDING_RIGHT), 1);
  EXPECT_EQ(hydroid_view_get_int(linear.view, HYDROID_VIEW_PADDING_BOTTOM), 4);
}

TEST(CApi, MeasuresTheChildrenOfAGroupOfThePlatform) {
  Host group(HYDROID_VIEW_KIND_GROUP);
  Host child(HYDROID_VIEW_KIND_VIEW);
  child.wantedWidth = child.wantedHeight = 100;
  hydroid_view_set_padding(group.view, 1, 1, 1, 1);
  hydroid_view_layout_params* params =
      hydroid_view_params_create(HYDROID_VIEW_PARAMS_MARGIN, -2, -1);
  hydroid_view_params_set_int(params, HYDROID_VIEW_PARAMS_RIGHT_MARGIN, 10);
  hydroid_view_set_layout_params(child.view, params);
  hydroid_view_group_add(group.view, child.view, -1);
  hydroid_view_params_destroy(params);

  hydroid_view_group_measure_child(group.view, child.view, exactly(50), exactly(40));
  EXPECT_EQ(hydroid_view_get_int(child.view, HYDROID_VIEW_MEASURED_WIDTH_AND_STATE),
            48 | hydroid::view::kMeasuredStateTooSmall);
  EXPECT_EQ(hydroid_view_get_int(child.view, HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE), 38);
  hydroid_view_group_measure_child_with_margins(group.view, child.view, exactly(50), 5, exactly(40),
                                                6);
  EXPECT_EQ(hydroid_view_get_int(child.view, HYDROID_VIEW_MEASURED_WIDTH_AND_STATE),
            33 | hydroid::view::kMeasuredStateTooSmall);
  EXPECT_EQ(hydroid_view_get_int(child.view, HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE), 32);
  EXPECT_EQ(hydroid_view_group_child_measure_spec(exactly(50), 5, -1), exactly(45));
}

TEST(CApi, LaysOutATable) {
  Host table(HYDROID_VIEW_KIND_TABLE_LAYOUT);
  Host row(HYDROID_VIEW_KIND_TABLE_ROW);
  Host a(HYDROID_VIEW_KIND_VIEW);
  Host b(HYDROID_VIEW_KIND_VIEW);
  a.wantedWidth = b.wantedWidth = 10;
  a.wantedHeight = b.wantedHeight = 20;
  hydroid_view_layout_params* params =
      hydroid_view_params_create(HYDROID_VIEW_PARAMS_TABLE_ROW, -2, -2);
  hydroid_view_params_set_int(params, HYDROID_VIEW_PARAMS_COLUMN, 2);
  hydroid_view_params_set_int(params, HYDROID_VIEW_PARAMS_SPAN, 1);
  EXPECT_EQ(hydroid_view_params_get_kind(params), HYDROID_VIEW_PARAMS_TABLE_ROW);
  EXPECT_EQ(hydroid_view_params_get_int(params, HYDROID_VIEW_PARAMS_COLUMN), 2);
  hydroid_view_set_layout_params(b.view, params);
  hydroid_view_params_destroy(params);
  hydroid_view_group_add(row.view, a.view, -1);
  hydroid_view_group_add(row.view, b.view, -1);
  hydroid_view_group_add(table.view, row.view, -1);

  hydroid_view_table_set_column(table.view, HYDROID_VIEW_TABLE_STRETCHABLE, 1, true);
  EXPECT_TRUE(hydroid_view_table_get_column(table.view, HYDROID_VIEW_TABLE_STRETCHABLE, 1));
  EXPECT_FALSE(hydroid_view_table_get_column(table.view, HYDROID_VIEW_TABLE_SHRINKABLE, 1));
  hydroid_view_measure(table.view, exactly(100), exactly(50));
  hydroid_view_layout(table.view, 0, 0, 100, 50);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_LEFT), 90);

  hydroid_view_table_set_column(table.view, HYDROID_VIEW_TABLE_COLLAPSED, 2, true);
  EXPECT_EQ(b.visibilityChanges, 1);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_VISIBILITY), 8);
}

TEST(CApi, LaysOutByRules) {
  Host layout(HYDROID_VIEW_KIND_RELATIVE_LAYOUT);
  Host a(HYDROID_VIEW_KIND_VIEW);
  Host b(HYDROID_VIEW_KIND_VIEW);
  a.wantedWidth = b.wantedWidth = 10;
  a.wantedHeight = b.wantedHeight = 20;
  hydroid_view_set_int(a.view, HYDROID_VIEW_ID, 5);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_ID), 5);
  hydroid_view_layout_params* params =
      hydroid_view_params_create(HYDROID_VIEW_PARAMS_RELATIVE, -2, -2);
  constexpr int32_t kBelow = 3;
  hydroid_view_params_set_rule(params, kBelow, 5);
  EXPECT_EQ(hydroid_view_params_get_rule(params, kBelow), 5);
  EXPECT_EQ(hydroid_view_params_get_kind(params), HYDROID_VIEW_PARAMS_RELATIVE);
  hydroid_view_set_layout_params(b.view, params);
  hydroid_view_params_destroy(params);
  hydroid_view_group_add(layout.view, a.view, -1);
  hydroid_view_group_add(layout.view, b.view, -1);
  hydroid_view_measure(layout.view, exactly(100), exactly(50));
  hydroid_view_layout(layout.view, 0, 0, 100, 50);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_TOP), 20);
}

TEST(CApi, LaysOutAGrid) {
  Host grid(HYDROID_VIEW_KIND_GRID_LAYOUT);
  Host a(HYDROID_VIEW_KIND_VIEW);
  a.wantedWidth = a.wantedHeight = 10;
  hydroid_view_set_int(grid.view, HYDROID_VIEW_GRID_COLUMN_COUNT, 3);
  hydroid_view_set_int(grid.view, HYDROID_VIEW_GRID_DEFAULT_GAP, 8);
  hydroid_view_set_int(grid.view, HYDROID_VIEW_GRID_USE_DEFAULT_MARGINS, 1);
  hydroid_view_layout_params* params = hydroid_view_params_create(HYDROID_VIEW_PARAMS_GRID, -2, -2);
  hydroid_view_params_set_grid_spec(params, true, {1, 2, 0, 0.5f});
  hydroid_view_grid_spec spec = hydroid_view_params_get_grid_spec(params, true);
  EXPECT_EQ(spec.start, 1);
  EXPECT_EQ(spec.size, 2);
  EXPECT_EQ(spec.weight, 0.5f);
  hydroid_view_set_layout_params(a.view, params);
  hydroid_view_group_add(grid.view, a.view, -1);
  hydroid_view_measure(grid.view, exactly(100), exactly(50));
  hydroid_view_layout(grid.view, 0, 0, 100, 50);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_LEFT), 4);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_RIGHT), 96);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_TOP), 4);
  // Not the row it was put in.
  spec = hydroid_view_params_get_grid_spec(params, false);
  EXPECT_EQ(spec.start, INT32_MIN);
  hydroid_view_params_destroy(params);
}

namespace {

hydroid_view_layout_params* constraintParams(int32_t width, int32_t height) {
  return hydroid_view_params_create(HYDROID_VIEW_PARAMS_CONSTRAINT, width, height);
}

void addWithId(Host& group, Host& child, int32_t id, hydroid_view_layout_params* params) {
  hydroid_view_set_int(child.view, HYDROID_VIEW_ID, id);
  hydroid_view_set_layout_params(child.view, params);
  hydroid_view_group_add(group.view, child.view, -1);
  hydroid_view_params_destroy(params);
}

}  // namespace

TEST(CApi, GivesBackTheConstraintsSet) {
  hydroid_view_layout_params* params = constraintParams(1, 2);
  EXPECT_EQ(hydroid_view_params_get_kind(params), HYDROID_VIEW_PARAMS_CONSTRAINT);
  const auto has = [&](int first, int last, int32_t value) {
    for (int attr = first; attr <= last; ++attr) {
      const auto constraint = static_cast<hydroid_view_constraint_attr>(attr);
      if (value != INT32_MAX) {
        EXPECT_EQ(hydroid_view_params_get_constraint(params, constraint), value) << attr;
      }
      hydroid_view_params_set_constraint(params, constraint, 1);
      EXPECT_EQ(hydroid_view_params_get_constraint(params, constraint), 1) << attr;
    }
  };
  has(HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT, HYDROID_VIEW_CONSTRAINT_CIRCLE, -1);
  has(HYDROID_VIEW_CONSTRAINT_CIRCLE_RADIUS, HYDROID_VIEW_CONSTRAINT_BASELINE_MARGIN, 0);
  has(HYDROID_VIEW_CONSTRAINT_GONE_LEFT_MARGIN, HYDROID_VIEW_CONSTRAINT_GONE_BASELINE_MARGIN,
      INT32_MIN);
  has(HYDROID_VIEW_CONSTRAINT_HORIZONTAL_CHAIN_STYLE, HYDROID_VIEW_CONSTRAINT_GUIDELINE_USE_RTL,
      INT32_MAX);
  for (int attr = HYDROID_VIEW_CONSTRAINT_CIRCLE_ANGLE;
       attr <= HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT; ++attr) {
    const auto constraint = static_cast<hydroid_view_constraint_attr>(attr);
    const float value = static_cast<float>(attr) + 0.25f;
    hydroid_view_params_set_constraint_float(params, constraint, value);
    EXPECT_EQ(hydroid_view_params_get_constraint_float(params, constraint), value) << attr;
  }
  EXPECT_STREQ(hydroid_view_params_get_dimension_ratio(params), "");
  hydroid_view_params_set_dimension_ratio(params, "16:9");
  EXPECT_STREQ(hydroid_view_params_get_dimension_ratio(params), "16:9");
  hydroid_view_params_destroy(params);

  Host layout(HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT);
  Host placeholder(HYDROID_VIEW_KIND_PLACEHOLDER);
  Host barrier(HYDROID_VIEW_KIND_BARRIER);
  for (const auto& [view, attr] :
       {std::pair(layout.view, HYDROID_VIEW_CONSTRAINT_MIN_WIDTH),
        std::pair(layout.view, HYDROID_VIEW_CONSTRAINT_MIN_HEIGHT),
        std::pair(layout.view, HYDROID_VIEW_CONSTRAINT_MAX_WIDTH),
        std::pair(layout.view, HYDROID_VIEW_CONSTRAINT_MAX_HEIGHT),
        std::pair(placeholder.view, HYDROID_VIEW_PLACEHOLDER_CONTENT_ID),
        std::pair(placeholder.view, HYDROID_VIEW_PLACEHOLDER_EMPTY_VISIBILITY),
        std::pair(barrier.view, HYDROID_VIEW_BARRIER_TYPE),
        std::pair(barrier.view, HYDROID_VIEW_BARRIER_ALLOWS_GONE_WIDGET),
        std::pair(barrier.view, HYDROID_VIEW_BARRIER_MARGIN)}) {
    const int32_t value = hydroid_view_get_int(view, attr) == 0 ? 1 : 0;
    hydroid_view_set_int(view, attr, value);
    EXPECT_EQ(hydroid_view_get_int(view, attr), value) << attr;
  }
}

TEST(CApi, LaysOutByConstraints) {
  Host layout(HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT);
  Host guideline(HYDROID_VIEW_KIND_GUIDELINE);
  Host barrier(HYDROID_VIEW_KIND_BARRIER);
  Host a(HYDROID_VIEW_KIND_VIEW);
  Host b(HYDROID_VIEW_KIND_VIEW);
  a.wantedWidth = b.wantedWidth = 10;
  a.wantedHeight = b.wantedHeight = 20;

  hydroid_view_layout_params* params = constraintParams(-2, -2);
  hydroid_view_params_set_constraint(params, HYDROID_VIEW_CONSTRAINT_ORIENTATION, 1);
  hydroid_view_params_set_constraint_float(params, HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT, 0.5f);
  addWithId(layout, guideline, 1, params);
  params = constraintParams(-2, -2);
  hydroid_view_params_set_constraint(params, HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT, 1);
  hydroid_view_params_set_constraint(params, HYDROID_VIEW_CONSTRAINT_TOP_TO_TOP, 0);
  addWithId(layout, a, 2, params);
  addWithId(layout, barrier, 3, constraintParams(-2, -2));
  hydroid_view_set_int(barrier.view, HYDROID_VIEW_BARRIER_TYPE, 1);
  const int32_t ids[] = {2};
  hydroid_view_helper_set_referenced_ids(barrier.view, ids, 1);
  params = constraintParams(-2, -2);
  hydroid_view_params_set_constraint(params, HYDROID_VIEW_CONSTRAINT_LEFT_TO_RIGHT, 3);
  hydroid_view_params_set_constraint(params, HYDROID_VIEW_CONSTRAINT_TOP_TO_BOTTOM, 2);
  addWithId(layout, b, 4, params);

  hydroid_view_measure(layout.view, exactly(100), exactly(100));
  hydroid_view_layout(layout.view, 0, 0, 100, 100);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_LEFT), 50);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_LEFT), 60);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_TOP), 20);

  hydroid_view_helper_set_referenced_ids(barrier.view, nullptr, 0);
  EXPECT_EQ(hydroid_view_get_int(layout.view, HYDROID_VIEW_LAYOUT_REQUESTED), 1);
}

TEST(CApi, PutsViewsInAFlow) {
  Host layout(HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT);
  Host flow(HYDROID_VIEW_KIND_FLOW);
  Host a(HYDROID_VIEW_KIND_VIEW);
  Host b(HYDROID_VIEW_KIND_VIEW);
  a.wantedWidth = b.wantedWidth = 10;
  a.wantedHeight = b.wantedHeight = 20;
  addWithId(layout, a, 1, constraintParams(-2, -2));
  addWithId(layout, b, 2, constraintParams(-2, -2));
  hydroid_view_layout_params* params = constraintParams(-2, -2);
  hydroid_view_params_set_constraint(params, HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT, 0);
  hydroid_view_params_set_constraint(params, HYDROID_VIEW_CONSTRAINT_TOP_TO_TOP, 0);
  addWithId(layout, flow, 3, params);
  const int32_t ids[] = {1, 2};
  hydroid_view_helper_set_referenced_ids(flow.view, ids, 2);
  for (int attr = HYDROID_VIEW_FLOW_ORIENTATION; attr <= HYDROID_VIEW_FLOW_LAST_VERTICAL_STYLE;
       ++attr) {
    hydroid_view_flow_set_int(flow.view, static_cast<hydroid_view_flow_attr>(attr), 0);
  }
  for (int attr = HYDROID_VIEW_FLOW_LAST_HORIZONTAL_STYLE;
       attr <= HYDROID_VIEW_FLOW_LAST_VERTICAL_STYLE; ++attr) {
    hydroid_view_flow_set_int(flow.view, static_cast<hydroid_view_flow_attr>(attr), -1);
  }
  for (int attr = HYDROID_VIEW_FLOW_HORIZONTAL_BIAS; attr <= HYDROID_VIEW_FLOW_LAST_VERTICAL_BIAS;
       ++attr) {
    hydroid_view_flow_set_float(flow.view, static_cast<hydroid_view_flow_attr>(attr), 0.5f);
  }
  hydroid_view_flow_set_int(flow.view, HYDROID_VIEW_FLOW_HORIZONTAL_GAP, 5);

  hydroid_view_measure(layout.view, exactly(100), exactly(100));
  hydroid_view_layout(layout.view, 0, 0, 100, 100);
  EXPECT_EQ(hydroid_view_get_int(a.view, HYDROID_VIEW_LEFT), 0);
  EXPECT_EQ(hydroid_view_get_int(b.view, HYDROID_VIEW_LEFT), 15);
  EXPECT_EQ(hydroid_view_get_int(flow.view, HYDROID_VIEW_RIGHT), 25);
}

namespace {

// Does something once, as it is measured or laid out.
struct Acting {
  explicit Acting(hydroid_view_kind kind = HYDROID_VIEW_KIND_VIEW) {
    hydroid_view_callbacks callbacks{};
    callbacks.on_measure = [](void* self, int32_t width, int32_t height) {
      auto& acting = *static_cast<Acting*>(self);
      hydroid_view_base_on_measure(acting.view, width, height);
      if (acting.onMeasure) std::exchange(acting.onMeasure, nullptr)();
    };
    callbacks.on_layout = [](void* self, bool changed, int32_t left, int32_t top, int32_t right,
                             int32_t bottom) {
      auto& acting = *static_cast<Acting*>(self);
      ++acting.layouts;
      hydroid_view_base_on_layout(acting.view, changed, left, top, right, bottom);
      if (acting.onLayout) std::exchange(acting.onLayout, nullptr)();
    };
    view = hydroid_view_create(kind, &callbacks, this);
  }
  Acting(const Acting&) = delete;
  Acting& operator=(const Acting&) = delete;
  ~Acting() { destroy(); }

  void destroy() {
    if (view) hydroid_view_destroy(std::exchange(view, nullptr));
  }

  hydroid_view* view;
  std::function<void()> onMeasure;
  std::function<void()> onLayout;
  int layouts = 0;
};

}  // namespace

TEST(CApi, DestroysAViewThatHasNoSizeYet) {
  hydroid_view* group = hydroid_view_create(HYDROID_VIEW_KIND_FRAME_LAYOUT, nullptr, nullptr);
  hydroid_view* child = nullptr;
  hydroid_view_callbacks callbacks{};
  callbacks.on_measure = [](void* view, int32_t, int32_t) {
    hydroid_view_destroy(std::exchange(*static_cast<hydroid_view**>(view), nullptr));
  };
  child = hydroid_view_create(HYDROID_VIEW_KIND_VIEW, &callbacks, &child);
  hydroid_view_group_add(group, child, -1);
  hydroid_view_measure(group, exactly(100), exactly(100));
  EXPECT_EQ(child, nullptr);
  EXPECT_EQ(hydroid_view_get_int(group, HYDROID_VIEW_MEASURED_WIDTH_AND_STATE), 100);
  hydroid_view_destroy(group);
}

TEST(CApi, DestroysAViewThatIsBeingMeasuredOrLaidOut) {
  for (const hydroid_view_kind kind :
       {HYDROID_VIEW_KIND_FRAME_LAYOUT, HYDROID_VIEW_KIND_LINEAR_LAYOUT,
        HYDROID_VIEW_KIND_RELATIVE_LAYOUT, HYDROID_VIEW_KIND_TABLE_LAYOUT,
        HYDROID_VIEW_KIND_TABLE_ROW, HYDROID_VIEW_KIND_GRID_LAYOUT,
        HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT}) {
    for (const bool parent : {false, true}) {
      for (const bool inLayout : {false, true}) {
        SCOPED_TRACE(std::to_string(kind) + (parent ? ", parent" : ", self") +
                     (inLayout ? ", layout" : ", measure"));
        Acting root(HYDROID_VIEW_KIND_FRAME_LAYOUT);
        Acting group(kind);
        Acting first, acting, last;
        hydroid_view_group_add(root.view, group.view, -1);
        for (const Acting* child : {&first, &acting, &last}) {
          hydroid_view_group_add(group.view, child->view, -1);
        }
        (inLayout ? acting.onLayout : acting.onMeasure) = [&] {
          (parent ? group : acting).destroy();
        };
        hydroid_view_measure(root.view, exactly(100), exactly(100));
        hydroid_view_layout(root.view, 0, 0, 100, 100);
        EXPECT_EQ((parent ? group : acting).view, nullptr);

        // The others go on, where they still have a parent.
        first.layouts = 0;
        for (const Acting* view : {&first, &last, &root}) hydroid_view_request_layout(view->view);
        hydroid_view_measure(root.view, exactly(100), exactly(100));
        hydroid_view_layout(root.view, 0, 0, 100, 100);
        EXPECT_EQ(first.layouts, parent ? 0 : 1);
      }
    }
  }
}
