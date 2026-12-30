/* C API of the view core of hydroid-view, used by the Swift views. It is not stable before 1.0. */
#ifndef HYDROID_VIEW_H
#define HYDROID_VIEW_H

#include <stdbool.h>
#include <stdint.h>

#include "hydroid/view/Version.h"

#if defined(__clang__)
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-extension"
#pragma clang assume_nonnull begin
#define HYDROID_VIEW_NULLABLE _Nullable
#else
#define HYDROID_VIEW_NULLABLE
#endif

/* An exception ends the process rather than get to code that is not C++. */
#ifdef __cplusplus
#define HYDROID_VIEW_NOEXCEPT noexcept
extern "C" {
#else
#define HYDROID_VIEW_NOEXCEPT
#endif

/* Version of the library that was built, "major.minor.patch". The string is static. */
const char* hydroid_view_version(void) HYDROID_VIEW_NOEXCEPT;

/* ---- Measure specs ----
 *
 * A size in pixels and a mode in one int, with the bits of android.view.View.MeasureSpec. */
typedef enum hydroid_view_measure_mode {
  HYDROID_VIEW_MEASURE_UNSPECIFIED = 0,
  HYDROID_VIEW_MEASURE_EXACTLY = 1,
  HYDROID_VIEW_MEASURE_AT_MOST = 2
} hydroid_view_measure_mode;

int32_t hydroid_view_measure_spec_make(int32_t size,
                                       hydroid_view_measure_mode mode) HYDROID_VIEW_NOEXCEPT;
hydroid_view_measure_mode hydroid_view_measure_spec_mode(int32_t spec) HYDROID_VIEW_NOEXCEPT;
int32_t hydroid_view_measure_spec_size(int32_t spec) HYDROID_VIEW_NOEXCEPT;

/* As View.resolveSizeAndState and View.getDefaultSize. */
int32_t hydroid_view_resolve_size_and_state(int32_t size, int32_t spec,
                                            int32_t child_measured_state) HYDROID_VIEW_NOEXCEPT;
int32_t hydroid_view_get_default_size(int32_t size, int32_t spec) HYDROID_VIEW_NOEXCEPT;

/* ---- Layout params ----
 *
 * What a view asks of its parent, of the kind of the parent. A handle is one owner of the params,
 * and the view that has them is another. After a change, set them on the view again, as in Android.
 */
typedef struct hydroid_view_layout_params hydroid_view_layout_params;

typedef enum hydroid_view_params_kind {
  HYDROID_VIEW_PARAMS_PLAIN = 0,
  HYDROID_VIEW_PARAMS_MARGIN = 1,
  HYDROID_VIEW_PARAMS_FRAME = 2,
  HYDROID_VIEW_PARAMS_LINEAR = 3,
  HYDROID_VIEW_PARAMS_RELATIVE = 4,
  /* These two are LINEAR as well. */
  HYDROID_VIEW_PARAMS_TABLE = 5,
  HYDROID_VIEW_PARAMS_TABLE_ROW = 6,
  HYDROID_VIEW_PARAMS_GRID = 7,
  HYDROID_VIEW_PARAMS_CONSTRAINT = 8
} hydroid_view_params_kind;

typedef enum hydroid_view_params_attr {
  HYDROID_VIEW_PARAMS_WIDTH = 0,
  HYDROID_VIEW_PARAMS_HEIGHT = 1,
  /* The kinds with margins. */
  HYDROID_VIEW_PARAMS_LEFT_MARGIN = 100,
  HYDROID_VIEW_PARAMS_TOP_MARGIN = 101,
  HYDROID_VIEW_PARAMS_RIGHT_MARGIN = 102,
  HYDROID_VIEW_PARAMS_BOTTOM_MARGIN = 103,
  HYDROID_VIEW_PARAMS_MARGIN_START = 104,
  HYDROID_VIEW_PARAMS_MARGIN_END = 105,
  /* FRAME and LINEAR. That of GRID can only be set, for the alignments of its specs. */
  HYDROID_VIEW_PARAMS_GRAVITY = 200,
  /* LINEAR, a float. */
  HYDROID_VIEW_PARAMS_WEIGHT = 300,
  /* TABLE_ROW. */
  HYDROID_VIEW_PARAMS_COLUMN = 400,
  HYDROID_VIEW_PARAMS_SPAN = 401,
  /* RELATIVE. 0 or 1. */
  HYDROID_VIEW_PARAMS_ALIGN_WITH_PARENT = 500
} hydroid_view_params_attr;

hydroid_view_layout_params* hydroid_view_params_create(hydroid_view_params_kind kind, int32_t width,
                                                       int32_t height) HYDROID_VIEW_NOEXCEPT;
/* New params of `kind`, with what that kind can take from `source`. */
hydroid_view_layout_params* hydroid_view_params_convert(
    hydroid_view_params_kind kind, const hydroid_view_layout_params* source) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_params_destroy(hydroid_view_layout_params* params) HYDROID_VIEW_NOEXCEPT;
hydroid_view_params_kind hydroid_view_params_get_kind(const hydroid_view_layout_params* params)
    HYDROID_VIEW_NOEXCEPT;
/* Whether both are handles of the same params. */
bool hydroid_view_params_same(const hydroid_view_layout_params* a,
                              const hydroid_view_layout_params* b) HYDROID_VIEW_NOEXCEPT;
int32_t hydroid_view_params_get_int(const hydroid_view_layout_params* params,
                                    hydroid_view_params_attr attr) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_params_set_int(hydroid_view_layout_params* params, hydroid_view_params_attr attr,
                                 int32_t value) HYDROID_VIEW_NOEXCEPT;
/* The four margins at once. As in Android, a start or an end margin that is set takes the place of
 * the left and the right one again, which it does not where those are set one by one. */
void hydroid_view_params_set_margins(hydroid_view_layout_params* params, int32_t left, int32_t top,
                                     int32_t right, int32_t bottom) HYDROID_VIEW_NOEXCEPT;
float hydroid_view_params_get_float(const hydroid_view_layout_params* params,
                                    hydroid_view_params_attr attr) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_params_set_float(hydroid_view_layout_params* params,
                                   hydroid_view_params_attr attr,
                                   float value) HYDROID_VIEW_NOEXCEPT;

/* A rule of RELATIVE params, by its number in android.widget.RelativeLayout. `subject` is the id of
 * another child, -1 for a rule about the layout, or 0 for none. */
void hydroid_view_params_set_rule(hydroid_view_layout_params* params, int32_t rule,
                                  int32_t subject) HYDROID_VIEW_NOEXCEPT;
int32_t hydroid_view_params_get_rule(const hydroid_view_layout_params* params,
                                     int32_t rule) HYDROID_VIEW_NOEXCEPT;

/* The rows or the columns of GRID params, as GridLayout.Spec. */
typedef struct hydroid_view_grid_spec {
  /* INT32_MIN for those after the child before. */
  int32_t start;
  int32_t size;
  /* A hydroid::view::GridLayout::Alignment. */
  int32_t alignment;
  float weight;
} hydroid_view_grid_spec;

void hydroid_view_params_set_grid_spec(hydroid_view_layout_params* params, bool column,
                                       hydroid_view_grid_spec spec) HYDROID_VIEW_NOEXCEPT;
hydroid_view_grid_spec hydroid_view_params_get_grid_spec(const hydroid_view_layout_params* params,
                                                         bool column) HYDROID_VIEW_NOEXCEPT;

/* What CONSTRAINT params have, with the names of ConstraintLayout.LayoutParams. */
typedef enum hydroid_view_constraint_attr {
  /* The id of another child, 0 for the layout, or -1 for none. */
  HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT = 0,
  HYDROID_VIEW_CONSTRAINT_LEFT_TO_RIGHT = 1,
  HYDROID_VIEW_CONSTRAINT_RIGHT_TO_LEFT = 2,
  HYDROID_VIEW_CONSTRAINT_RIGHT_TO_RIGHT = 3,
  HYDROID_VIEW_CONSTRAINT_START_TO_START = 4,
  HYDROID_VIEW_CONSTRAINT_START_TO_END = 5,
  HYDROID_VIEW_CONSTRAINT_END_TO_START = 6,
  HYDROID_VIEW_CONSTRAINT_END_TO_END = 7,
  HYDROID_VIEW_CONSTRAINT_TOP_TO_TOP = 8,
  HYDROID_VIEW_CONSTRAINT_TOP_TO_BOTTOM = 9,
  HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_TOP = 10,
  HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_BOTTOM = 11,
  HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BASELINE = 12,
  HYDROID_VIEW_CONSTRAINT_BASELINE_TO_TOP = 13,
  HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BOTTOM = 14,
  HYDROID_VIEW_CONSTRAINT_CIRCLE = 15,
  /* In pixels. INT32_MIN is a gone margin that is not set. */
  HYDROID_VIEW_CONSTRAINT_CIRCLE_RADIUS = 16,
  HYDROID_VIEW_CONSTRAINT_BASELINE_MARGIN = 17,
  HYDROID_VIEW_CONSTRAINT_GONE_LEFT_MARGIN = 18,
  HYDROID_VIEW_CONSTRAINT_GONE_TOP_MARGIN = 19,
  HYDROID_VIEW_CONSTRAINT_GONE_RIGHT_MARGIN = 20,
  HYDROID_VIEW_CONSTRAINT_GONE_BOTTOM_MARGIN = 21,
  HYDROID_VIEW_CONSTRAINT_GONE_START_MARGIN = 22,
  HYDROID_VIEW_CONSTRAINT_GONE_END_MARGIN = 23,
  HYDROID_VIEW_CONSTRAINT_GONE_BASELINE_MARGIN = 24,
  /* With the values of Android. Those that are on or off are 0 or 1. */
  HYDROID_VIEW_CONSTRAINT_HORIZONTAL_CHAIN_STYLE = 40,
  HYDROID_VIEW_CONSTRAINT_VERTICAL_CHAIN_STYLE = 41,
  HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_WIDTH = 42,
  HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_HEIGHT = 43,
  HYDROID_VIEW_CONSTRAINT_MATCH_MIN_WIDTH = 44,
  HYDROID_VIEW_CONSTRAINT_MATCH_MIN_HEIGHT = 45,
  HYDROID_VIEW_CONSTRAINT_MATCH_MAX_WIDTH = 46,
  HYDROID_VIEW_CONSTRAINT_MATCH_MAX_HEIGHT = 47,
  HYDROID_VIEW_CONSTRAINT_CONSTRAINED_WIDTH = 48,
  HYDROID_VIEW_CONSTRAINT_CONSTRAINED_HEIGHT = 49,
  HYDROID_VIEW_CONSTRAINT_WRAP_BEHAVIOR_IN_PARENT = 50,
  HYDROID_VIEW_CONSTRAINT_ORIENTATION = 51,
  HYDROID_VIEW_CONSTRAINT_GUIDE_BEGIN = 52,
  HYDROID_VIEW_CONSTRAINT_GUIDE_END = 53,
  HYDROID_VIEW_CONSTRAINT_GUIDELINE_USE_RTL = 54,
  /* Floats. */
  HYDROID_VIEW_CONSTRAINT_CIRCLE_ANGLE = 80,
  HYDROID_VIEW_CONSTRAINT_HORIZONTAL_BIAS = 81,
  HYDROID_VIEW_CONSTRAINT_VERTICAL_BIAS = 82,
  HYDROID_VIEW_CONSTRAINT_HORIZONTAL_WEIGHT = 83,
  HYDROID_VIEW_CONSTRAINT_VERTICAL_WEIGHT = 84,
  HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_WIDTH = 85,
  HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_HEIGHT = 86,
  HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT = 87
} hydroid_view_constraint_attr;

int32_t hydroid_view_params_get_constraint(const hydroid_view_layout_params* params,
                                           hydroid_view_constraint_attr attr) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_params_set_constraint(hydroid_view_layout_params* params,
                                        hydroid_view_constraint_attr attr,
                                        int32_t value) HYDROID_VIEW_NOEXCEPT;
float hydroid_view_params_get_constraint_float(const hydroid_view_layout_params* params,
                                               hydroid_view_constraint_attr attr)
    HYDROID_VIEW_NOEXCEPT;
void hydroid_view_params_set_constraint_float(hydroid_view_layout_params* params,
                                              hydroid_view_constraint_attr attr,
                                              float value) HYDROID_VIEW_NOEXCEPT;
/* As "16:9", or "" for none. What it gives back is there until the ratio is set again. */
const char* hydroid_view_params_get_dimension_ratio(const hydroid_view_layout_params* params)
    HYDROID_VIEW_NOEXCEPT;
void hydroid_view_params_set_dimension_ratio(hydroid_view_layout_params* params,
                                             const char* ratio) HYDROID_VIEW_NOEXCEPT;

/* ---- Views ----
 *
 * The size and position of a view of the platform, which owns this and keeps the tree of these the
 * same as its own. All use is on the UI thread. What Android throws an exception for ends the
 * process, as it does an app there. */
typedef struct hydroid_view hydroid_view;

typedef enum hydroid_view_kind {
  HYDROID_VIEW_KIND_VIEW = 0,
  HYDROID_VIEW_KIND_GROUP = 1,
  HYDROID_VIEW_KIND_FRAME_LAYOUT = 2,
  HYDROID_VIEW_KIND_LINEAR_LAYOUT = 3,
  HYDROID_VIEW_KIND_RELATIVE_LAYOUT = 4,
  /* These two are LINEAR_LAYOUTs as well. */
  HYDROID_VIEW_KIND_TABLE_LAYOUT = 5,
  HYDROID_VIEW_KIND_TABLE_ROW = 6,
  HYDROID_VIEW_KIND_GRID_LAYOUT = 7,
  /* No groups. */
  HYDROID_VIEW_KIND_SPACE = 8,
  HYDROID_VIEW_KIND_VIEW_STUB = 9,
  /* A group. The rest are for the children of one, and no groups. */
  HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT = 10,
  HYDROID_VIEW_KIND_GUIDELINE = 11,
  HYDROID_VIEW_KIND_PLACEHOLDER = 12,
  /* These are helpers. */
  HYDROID_VIEW_KIND_BARRIER = 13,
  HYDROID_VIEW_KIND_CONSTRAINT_GROUP = 14,
  HYDROID_VIEW_KIND_FLOW = 15
} hydroid_view_kind;

/* What a view of the platform overrides, with the names of android.view.View. Each may be null, for
 * what the kind of the view does. One that is not null can call hydroid_view_base_* for that. */
typedef struct hydroid_view_callbacks {
  /* Has to call hydroid_view_set_measured_dimension or hydroid_view_base_on_measure. */
  void (*HYDROID_VIEW_NULLABLE on_measure)(void* HYDROID_VIEW_NULLABLE context, int32_t width_spec,
                                           int32_t height_spec);
  void (*HYDROID_VIEW_NULLABLE on_layout)(void* HYDROID_VIEW_NULLABLE context, bool changed,
                                          int32_t left, int32_t top, int32_t right, int32_t bottom);
  void (*HYDROID_VIEW_NULLABLE on_size_changed)(void* HYDROID_VIEW_NULLABLE context, int32_t width,
                                                int32_t height, int32_t old_width,
                                                int32_t old_height);
  int32_t (*HYDROID_VIEW_NULLABLE get_baseline)(void* HYDROID_VIEW_NULLABLE context);
  /* The view has another visibility, which its parent may have set. */
  void (*HYDROID_VIEW_NULLABLE on_visibility_changed)(void* HYDROID_VIEW_NULLABLE context);
  /* The view has a new position or size. */
  void (*HYDROID_VIEW_NULLABLE on_frame_changed)(void* HYDROID_VIEW_NULLABLE context);
  /* A layout was requested and this view has no parent here, so hydroid_view_measure and
   * hydroid_view_layout have to be called on it. It also comes at the end of hydroid_view_layout,
   * for a view that asked during that and was not laid out since. Call both once more then, and
   * wait for the next frame if it comes again, as a view may ask every time. In the layout that
   * follows from it, it also comes for a view that was laid out since, unless that view, or one
   * that it is in, is hidden or leaves later in the same layout. */
  void (*HYDROID_VIEW_NULLABLE on_root_layout_requested)(void* HYDROID_VIEW_NULLABLE context);
} hydroid_view_callbacks;

typedef enum hydroid_view_attr {
  /* View.VISIBLE, INVISIBLE or GONE. */
  HYDROID_VIEW_VISIBILITY = 0,
  HYDROID_VIEW_MINIMUM_WIDTH = 1,
  HYDROID_VIEW_MINIMUM_HEIGHT = 2,
  /* View.LAYOUT_DIRECTION_*, as it was set. */
  HYDROID_VIEW_RAW_LAYOUT_DIRECTION = 3,
  /* -1 for none. */
  HYDROID_VIEW_ID = 4,

  /* These cannot be set. */
  HYDROID_VIEW_LAYOUT_DIRECTION = 50,
  HYDROID_VIEW_PADDING_LEFT = 51,
  HYDROID_VIEW_PADDING_TOP = 52,
  HYDROID_VIEW_PADDING_RIGHT = 53,
  HYDROID_VIEW_PADDING_BOTTOM = 54,
  HYDROID_VIEW_MEASURED_WIDTH_AND_STATE = 55,
  HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE = 56,
  HYDROID_VIEW_MEASURED_STATE = 57,
  HYDROID_VIEW_LEFT = 58,
  HYDROID_VIEW_TOP = 59,
  HYDROID_VIEW_RIGHT = 60,
  HYDROID_VIEW_BOTTOM = 61,
  /* 0 or 1. */
  HYDROID_VIEW_LAYOUT_REQUESTED = 62,

  /* FRAME_LAYOUT. 0 or 1. */
  HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN = 200,

  /* LINEAR_LAYOUT. */
  HYDROID_VIEW_LINEAR_ORIENTATION = 300,
  HYDROID_VIEW_LINEAR_GRAVITY = 301,
  HYDROID_VIEW_LINEAR_BASELINE_ALIGNED = 302,
  HYDROID_VIEW_LINEAR_BASELINE_ALIGNED_CHILD_INDEX = 303,
  HYDROID_VIEW_LINEAR_MEASURE_WITH_LARGEST_CHILD = 304,
  HYDROID_VIEW_LINEAR_SHOW_DIVIDERS = 305,
  /* A float. */
  HYDROID_VIEW_LINEAR_WEIGHT_SUM = 306,

  /* RELATIVE_LAYOUT. The second is the id of a child. */
  HYDROID_VIEW_RELATIVE_GRAVITY = 400,
  HYDROID_VIEW_RELATIVE_IGNORE_GRAVITY = 401,

  /* TABLE_LAYOUT. 0 or 1. */
  HYDROID_VIEW_TABLE_SHRINK_ALL = 500,
  HYDROID_VIEW_TABLE_STRETCH_ALL = 501,

  /* GRID_LAYOUT. INT32_MIN is a count that is not set. */
  HYDROID_VIEW_GRID_ORIENTATION = 600,
  HYDROID_VIEW_GRID_ROW_COUNT = 601,
  HYDROID_VIEW_GRID_COLUMN_COUNT = 602,
  HYDROID_VIEW_GRID_USE_DEFAULT_MARGINS = 603,
  HYDROID_VIEW_GRID_DEFAULT_GAP = 604,
  HYDROID_VIEW_GRID_ALIGNMENT_MODE = 605,
  HYDROID_VIEW_GRID_ROW_ORDER_PRESERVED = 606,
  HYDROID_VIEW_GRID_COLUMN_ORDER_PRESERVED = 607,

  /* CONSTRAINT_LAYOUT. */
  HYDROID_VIEW_CONSTRAINT_MIN_WIDTH = 700,
  HYDROID_VIEW_CONSTRAINT_MIN_HEIGHT = 701,
  HYDROID_VIEW_CONSTRAINT_MAX_WIDTH = 702,
  HYDROID_VIEW_CONSTRAINT_MAX_HEIGHT = 703,

  /* PLACEHOLDER. The first is the id of a child, or -1. */
  HYDROID_VIEW_PLACEHOLDER_CONTENT_ID = 800,
  HYDROID_VIEW_PLACEHOLDER_EMPTY_VISIBILITY = 801,

  /* BARRIER. */
  HYDROID_VIEW_BARRIER_TYPE = 900,
  HYDROID_VIEW_BARRIER_ALLOWS_GONE_WIDGET = 901,
  HYDROID_VIEW_BARRIER_MARGIN = 902
} hydroid_view_attr;

/* `context` is what the callbacks get. */
hydroid_view* hydroid_view_create(hydroid_view_kind kind,
                                  const hydroid_view_callbacks* HYDROID_VIEW_NULLABLE callbacks,
                                  void* HYDROID_VIEW_NULLABLE context) HYDROID_VIEW_NOEXCEPT;
/* The view leaves its parent and its children, and has no more callbacks. During
 * hydroid_view_measure and hydroid_view_layout a callback may do this to any view, also to the one
 * it is of or to one above that. During other functions it may not do this to the view it is of,
 * nor to those the function is called with, nor to one above any of these. */
void hydroid_view_destroy(hydroid_view* view) HYDROID_VIEW_NOEXCEPT;

int32_t hydroid_view_get_int(hydroid_view* view, hydroid_view_attr attr) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_set_int(hydroid_view* view, hydroid_view_attr attr,
                          int32_t value) HYDROID_VIEW_NOEXCEPT;
float hydroid_view_get_float(hydroid_view* view, hydroid_view_attr attr) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_set_float(hydroid_view* view, hydroid_view_attr attr,
                            float value) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_set_padding(hydroid_view* view, int32_t left, int32_t top, int32_t right,
                              int32_t bottom) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_set_padding_relative(hydroid_view* view, int32_t start, int32_t top, int32_t end,
                                       int32_t bottom) HYDROID_VIEW_NOEXCEPT;
/* The size of the divider of a LINEAR_LAYOUT. */
void hydroid_view_linear_set_divider_size(hydroid_view* view, int32_t width,
                                          int32_t height) HYDROID_VIEW_NOEXCEPT;

/* What a column of a TABLE_LAYOUT does. */
typedef enum hydroid_view_table_column {
  HYDROID_VIEW_TABLE_COLLAPSED = 0,
  HYDROID_VIEW_TABLE_SHRINKABLE = 1,
  HYDROID_VIEW_TABLE_STRETCHABLE = 2
} hydroid_view_table_column;

void hydroid_view_table_set_column(hydroid_view* view, hydroid_view_table_column what,
                                   int32_t column, bool value) HYDROID_VIEW_NOEXCEPT;
bool hydroid_view_table_get_column(hydroid_view* view, hydroid_view_table_column what,
                                   int32_t column) HYDROID_VIEW_NOEXCEPT;

/* What a FLOW does, with the names and the values of androidx.constraintlayout.helper.widget.Flow.
 */
typedef enum hydroid_view_flow_attr {
  HYDROID_VIEW_FLOW_ORIENTATION = 0,
  HYDROID_VIEW_FLOW_WRAP_MODE = 1,
  HYDROID_VIEW_FLOW_HORIZONTAL_ALIGN = 2,
  HYDROID_VIEW_FLOW_VERTICAL_ALIGN = 3,
  HYDROID_VIEW_FLOW_HORIZONTAL_GAP = 4,
  HYDROID_VIEW_FLOW_VERTICAL_GAP = 5,
  HYDROID_VIEW_FLOW_MAX_ELEMENTS_WRAP = 6,
  HYDROID_VIEW_FLOW_HORIZONTAL_STYLE = 7,
  HYDROID_VIEW_FLOW_VERTICAL_STYLE = 8,
  /* -1 for the style of the other lines. */
  HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_STYLE = 9,
  HYDROID_VIEW_FLOW_FIRST_VERTICAL_STYLE = 10,
  HYDROID_VIEW_FLOW_LAST_HORIZONTAL_STYLE = 11,
  HYDROID_VIEW_FLOW_LAST_VERTICAL_STYLE = 12,
  /* Floats. */
  HYDROID_VIEW_FLOW_HORIZONTAL_BIAS = 20,
  HYDROID_VIEW_FLOW_VERTICAL_BIAS = 21,
  HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_BIAS = 22,
  HYDROID_VIEW_FLOW_FIRST_VERTICAL_BIAS = 23,
  HYDROID_VIEW_FLOW_LAST_HORIZONTAL_BIAS = 24,
  HYDROID_VIEW_FLOW_LAST_VERTICAL_BIAS = 25
} hydroid_view_flow_attr;

void hydroid_view_flow_set_int(hydroid_view* view, hydroid_view_flow_attr attr,
                               int32_t value) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_flow_set_float(hydroid_view* view, hydroid_view_flow_attr attr,
                                 float value) HYDROID_VIEW_NOEXCEPT;

/* The children of the CONSTRAINT_LAYOUT that a helper is about. `ids` may be null for none. */
void hydroid_view_helper_set_referenced_ids(hydroid_view* view,
                                            const int32_t* HYDROID_VIEW_NULLABLE ids,
                                            int32_t count) HYDROID_VIEW_NOEXCEPT;

/* What a view with no parent here inherits, and what View.LAYOUT_DIRECTION_LOCALE is. */
void hydroid_view_set_inherited_layout_direction(hydroid_view* view,
                                                 bool rtl) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_set_locale_layout_direction(bool rtl) HYDROID_VIEW_NOEXCEPT;

void hydroid_view_measure(hydroid_view* view, int32_t width_spec,
                          int32_t height_spec) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_layout(hydroid_view* view, int32_t left, int32_t top, int32_t right,
                         int32_t bottom) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_request_layout(hydroid_view* view) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_force_layout(hydroid_view* view) HYDROID_VIEW_NOEXCEPT;
int32_t hydroid_view_get_baseline(hydroid_view* view) HYDROID_VIEW_NOEXCEPT;

/* For the callbacks. */
void hydroid_view_set_measured_dimension(hydroid_view* view, int32_t width,
                                         int32_t height) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_base_on_measure(hydroid_view* view, int32_t width_spec,
                                  int32_t height_spec) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_base_on_layout(hydroid_view* view, bool changed, int32_t left, int32_t top,
                                 int32_t right, int32_t bottom) HYDROID_VIEW_NOEXCEPT;
int32_t hydroid_view_base_get_baseline(hydroid_view* view) HYDROID_VIEW_NOEXCEPT;

/* A new handle of the params of the view, or null. */
hydroid_view_layout_params* HYDROID_VIEW_NULLABLE
hydroid_view_get_layout_params(const hydroid_view* view) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_set_layout_params(hydroid_view* view,
                                    const hydroid_view_layout_params* params) HYDROID_VIEW_NOEXCEPT;

/* ---- Groups ----
 *
 * `group` is of a kind that is one. */

/* At the end where `index` is below 0. A child with no params gets the group's default ones. */
void hydroid_view_group_add(hydroid_view* group, hydroid_view* child,
                            int32_t index) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_group_remove(hydroid_view* group, hydroid_view* child) HYDROID_VIEW_NOEXCEPT;
hydroid_view_layout_params* hydroid_view_group_generate_default_params(hydroid_view* group)
    HYDROID_VIEW_NOEXCEPT;
hydroid_view_layout_params* hydroid_view_group_generate_params(
    hydroid_view* group, const hydroid_view_layout_params* source) HYDROID_VIEW_NOEXCEPT;
bool hydroid_view_group_check_params(
    const hydroid_view* group, const hydroid_view_layout_params* params) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_group_measure_child(hydroid_view* group, hydroid_view* child, int32_t width_spec,
                                      int32_t height_spec) HYDROID_VIEW_NOEXCEPT;
void hydroid_view_group_measure_child_with_margins(hydroid_view* group, hydroid_view* child,
                                                   int32_t width_spec, int32_t width_used,
                                                   int32_t height_spec,
                                                   int32_t height_used) HYDROID_VIEW_NOEXCEPT;
/* As ViewGroup.getChildMeasureSpec. */
int32_t hydroid_view_group_child_measure_spec(int32_t spec, int32_t padding,
                                              int32_t dimension) HYDROID_VIEW_NOEXCEPT;

#ifdef __cplusplus
}
#endif

#if defined(__clang__)
#pragma clang assume_nonnull end
#pragma clang diagnostic pop
#endif

#endif
