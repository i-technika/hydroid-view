// The views and layout params of the C API.

#include <memory>
#include <optional>
#include <stdexcept>
#include <type_traits>
#include <utility>
#include <vector>

#include "LayoutPass.h"
#include "hydroid/view/Barrier.h"
#include "hydroid/view/ConstraintHelper.h"
#include "hydroid/view/ConstraintLayout.h"
#include "hydroid/view/Flow.h"
#include "hydroid/view/FrameLayout.h"
#include "hydroid/view/GridLayout.h"
#include "hydroid/view/Guideline.h"
#include "hydroid/view/LinearLayout.h"
#include "hydroid/view/Placeholder.h"
#include "hydroid/view/RelativeLayout.h"
#include "hydroid/view/Space.h"
#include "hydroid/view/TableLayout.h"
#include "hydroid/view/TableRow.h"
#include "hydroid/view/ViewGroup.h"
#include "hydroid/view/ViewStub.h"
#include "hydroid_view.h"

using namespace hydroid::view;

struct hydroid_view_layout_params {
  std::shared_ptr<LayoutParams> value;
};

// The handle of a view is the view itself, of a class that asks the callbacks first.
struct hydroid_view {
  virtual ~hydroid_view() = default;

  virtual View& view() = 0;
  const View& view() const { return const_cast<hydroid_view*>(this)->view(); }
  virtual void setMeasured(int32_t width, int32_t height) = 0;
  virtual void baseOnMeasure(MeasureSpec width, MeasureSpec height) = 0;
  virtual void baseOnLayout(bool changed, int32_t left, int32_t top, int32_t right,
                            int32_t bottom) = 0;
  virtual int32_t baseGetBaseline() = 0;

  // Those of a group.
  virtual std::shared_ptr<LayoutParams> defaultParams() = 0;
  virtual std::shared_ptr<LayoutParams> paramsFrom(const std::shared_ptr<LayoutParams>& source) = 0;
  virtual bool checkParams(const LayoutParams& params) const = 0;
  virtual void measureOne(View& child, MeasureSpec width, MeasureSpec height) = 0;
  virtual void measureOneWithMargins(View& child, MeasureSpec width, int32_t widthUsed,
                                     MeasureSpec height, int32_t heightUsed) = 0;

  hydroid_view_callbacks callbacks{};
  void* context = nullptr;
};

namespace {

[[noreturn]] void failNotAGroup() { throw std::invalid_argument("The view is not a ViewGroup"); }

[[noreturn]] void failNoKind() { throw std::invalid_argument("There is no such kind"); }

template <class Base>
class Hosted final : public hydroid_view, public Base {
  static constexpr bool kIsGroup = std::is_base_of_v<ViewGroup, Base>;

 public:
  View& view() override { return *this; }
  void setMeasured(int32_t width, int32_t height) override {
    this->setMeasuredDimension(width, height);
  }
  void baseOnMeasure(MeasureSpec width, MeasureSpec height) override {
    Base::onMeasure(width, height);
  }
  void baseOnLayout(bool changed, int32_t left, int32_t top, int32_t right,
                    int32_t bottom) override {
    Base::onLayout(changed, left, top, right, bottom);
  }
  int32_t baseGetBaseline() override { return Base::getBaseline(); }

  std::shared_ptr<LayoutParams> defaultParams() override {
    if constexpr (kIsGroup) {
      return this->generateDefaultLayoutParams();
    } else {
      failNotAGroup();
    }
  }
  std::shared_ptr<LayoutParams> paramsFrom(const std::shared_ptr<LayoutParams>& source) override {
    if constexpr (kIsGroup) {
      return this->generateLayoutParams(source);
    } else {
      failNotAGroup();
    }
  }
  bool checkParams(const LayoutParams& params) const override {
    if constexpr (kIsGroup) {
      return this->checkLayoutParams(params);
    } else {
      failNotAGroup();
    }
  }
  void measureOne(View& child, MeasureSpec width, MeasureSpec height) override {
    if constexpr (kIsGroup) {
      return this->measureChild(child, width, height);
    } else {
      failNotAGroup();
    }
  }
  void measureOneWithMargins(View& child, MeasureSpec width, int32_t widthUsed, MeasureSpec height,
                             int32_t heightUsed) override {
    if constexpr (kIsGroup) {
      return this->measureChildWithMargins(child, width, widthUsed, height, heightUsed);
    } else {
      failNotAGroup();
    }
  }

  int32_t getBaseline() override {
    return callbacks.get_baseline ? callbacks.get_baseline(context) : Base::getBaseline();
  }

 protected:
  void onMeasure(MeasureSpec width, MeasureSpec height) override {
    if (!callbacks.on_measure) return Base::onMeasure(width, height);
    callbacks.on_measure(context, width.bits(), height.bits());
    // There are none any more once it is destroyed, which it may be before it has a size.
    if (!callbacks.on_measure) this->setMeasuredDimension(0, 0);
  }
  void onLayout(bool changed, Int left, Int top, Int right, Int bottom) override {
    if (!callbacks.on_layout) return Base::onLayout(changed, left, top, right, bottom);
    callbacks.on_layout(context, changed, left, top, right, bottom);
  }
  void onSizeChanged(Int width, Int height, Int oldWidth, Int oldHeight) override {
    Base::onSizeChanged(width, height, oldWidth, oldHeight);
    if (callbacks.on_size_changed) {
      callbacks.on_size_changed(context, width, height, oldWidth, oldHeight);
    }
  }
  void onVisibilityChanged() override {
    if (callbacks.on_visibility_changed) callbacks.on_visibility_changed(context);
  }
  void onFrameChanged() override {
    if (callbacks.on_frame_changed) callbacks.on_frame_changed(context);
  }
  void onRootLayoutRequested() override {
    if (callbacks.on_root_layout_requested) callbacks.on_root_layout_requested(context);
  }
};

std::unique_ptr<hydroid_view> makeView(hydroid_view_kind kind) {
  switch (kind) {
    case HYDROID_VIEW_KIND_VIEW: return std::make_unique<Hosted<View>>();
    case HYDROID_VIEW_KIND_GROUP: return std::make_unique<Hosted<ViewGroup>>();
    case HYDROID_VIEW_KIND_FRAME_LAYOUT: return std::make_unique<Hosted<FrameLayout>>();
    case HYDROID_VIEW_KIND_LINEAR_LAYOUT: return std::make_unique<Hosted<LinearLayout>>();
    case HYDROID_VIEW_KIND_RELATIVE_LAYOUT: return std::make_unique<Hosted<RelativeLayout>>();
    case HYDROID_VIEW_KIND_TABLE_LAYOUT: return std::make_unique<Hosted<TableLayout>>();
    case HYDROID_VIEW_KIND_TABLE_ROW: return std::make_unique<Hosted<TableRow>>();
    case HYDROID_VIEW_KIND_GRID_LAYOUT: return std::make_unique<Hosted<GridLayout>>();
    case HYDROID_VIEW_KIND_SPACE: return std::make_unique<Hosted<Space>>();
    case HYDROID_VIEW_KIND_VIEW_STUB: return std::make_unique<Hosted<ViewStub>>();
    case HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT: return std::make_unique<Hosted<ConstraintLayout>>();
    case HYDROID_VIEW_KIND_GUIDELINE: return std::make_unique<Hosted<Guideline>>();
    case HYDROID_VIEW_KIND_PLACEHOLDER: return std::make_unique<Hosted<Placeholder>>();
    case HYDROID_VIEW_KIND_BARRIER: return std::make_unique<Hosted<Barrier>>();
    case HYDROID_VIEW_KIND_CONSTRAINT_GROUP: return std::make_unique<Hosted<Group>>();
    case HYDROID_VIEW_KIND_FLOW: return std::make_unique<Hosted<Flow>>();
  }
  failNoKind();
}

hydroid_view_layout_params* handleOf(std::shared_ptr<LayoutParams> params) {
  return new hydroid_view_layout_params{std::move(params)};
}

// `object` as a `T`, which is what has the attribute asked for.
template <class T, class U>
T& as(U& object) {
  if (T* found = dynamic_cast<T*>(&object)) return *found;
  throw std::invalid_argument("There is no such attribute in an object of this kind");
}

[[noreturn]] void failNoAttribute() {
  throw std::invalid_argument("There is no such attribute of this type, or it cannot be set");
}

MeasureSpec specOf(int32_t bits) { return MeasureSpec::fromBits(bits); }

LayoutDirection directionOf(bool rtl) { return rtl ? LayoutDirection::Rtl : LayoutDirection::Ltr; }

RelativeLayout::Rule ruleOf(int32_t rule) {
  if (rule >= 0 && rule < RelativeLayout::kRuleCount)
    return static_cast<RelativeLayout::Rule>(rule);
  throw std::invalid_argument("There is no such rule");
}

// Calls `function` with the field of the params that is not a float.
template <class Function>
void withConstraint(ConstraintLayout::LayoutParams& params, hydroid_view_constraint_attr attr,
                    Function function) {
  switch (attr) {
    case HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT: return function(params.leftToLeft);
    case HYDROID_VIEW_CONSTRAINT_LEFT_TO_RIGHT: return function(params.leftToRight);
    case HYDROID_VIEW_CONSTRAINT_RIGHT_TO_LEFT: return function(params.rightToLeft);
    case HYDROID_VIEW_CONSTRAINT_RIGHT_TO_RIGHT: return function(params.rightToRight);
    case HYDROID_VIEW_CONSTRAINT_START_TO_START: return function(params.startToStart);
    case HYDROID_VIEW_CONSTRAINT_START_TO_END: return function(params.startToEnd);
    case HYDROID_VIEW_CONSTRAINT_END_TO_START: return function(params.endToStart);
    case HYDROID_VIEW_CONSTRAINT_END_TO_END: return function(params.endToEnd);
    case HYDROID_VIEW_CONSTRAINT_TOP_TO_TOP: return function(params.topToTop);
    case HYDROID_VIEW_CONSTRAINT_TOP_TO_BOTTOM: return function(params.topToBottom);
    case HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_TOP: return function(params.bottomToTop);
    case HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_BOTTOM: return function(params.bottomToBottom);
    case HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BASELINE: return function(params.baselineToBaseline);
    case HYDROID_VIEW_CONSTRAINT_BASELINE_TO_TOP: return function(params.baselineToTop);
    case HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BOTTOM: return function(params.baselineToBottom);
    case HYDROID_VIEW_CONSTRAINT_CIRCLE: return function(params.circleConstraint);
    case HYDROID_VIEW_CONSTRAINT_CIRCLE_RADIUS: return function(params.circleRadius);
    case HYDROID_VIEW_CONSTRAINT_BASELINE_MARGIN: return function(params.baselineMargin);
    case HYDROID_VIEW_CONSTRAINT_GONE_LEFT_MARGIN: return function(params.goneLeftMargin);
    case HYDROID_VIEW_CONSTRAINT_GONE_TOP_MARGIN: return function(params.goneTopMargin);
    case HYDROID_VIEW_CONSTRAINT_GONE_RIGHT_MARGIN: return function(params.goneRightMargin);
    case HYDROID_VIEW_CONSTRAINT_GONE_BOTTOM_MARGIN: return function(params.goneBottomMargin);
    case HYDROID_VIEW_CONSTRAINT_GONE_START_MARGIN: return function(params.goneStartMargin);
    case HYDROID_VIEW_CONSTRAINT_GONE_END_MARGIN: return function(params.goneEndMargin);
    case HYDROID_VIEW_CONSTRAINT_GONE_BASELINE_MARGIN: return function(params.goneBaselineMargin);
    case HYDROID_VIEW_CONSTRAINT_HORIZONTAL_CHAIN_STYLE:
      return function(params.horizontalChainStyle);
    case HYDROID_VIEW_CONSTRAINT_VERTICAL_CHAIN_STYLE: return function(params.verticalChainStyle);
    case HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_WIDTH:
      return function(params.matchConstraintDefaultWidth);
    case HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_HEIGHT:
      return function(params.matchConstraintDefaultHeight);
    case HYDROID_VIEW_CONSTRAINT_MATCH_MIN_WIDTH: return function(params.matchConstraintMinWidth);
    case HYDROID_VIEW_CONSTRAINT_MATCH_MIN_HEIGHT: return function(params.matchConstraintMinHeight);
    case HYDROID_VIEW_CONSTRAINT_MATCH_MAX_WIDTH: return function(params.matchConstraintMaxWidth);
    case HYDROID_VIEW_CONSTRAINT_MATCH_MAX_HEIGHT: return function(params.matchConstraintMaxHeight);
    case HYDROID_VIEW_CONSTRAINT_CONSTRAINED_WIDTH: return function(params.constrainedWidth);
    case HYDROID_VIEW_CONSTRAINT_CONSTRAINED_HEIGHT: return function(params.constrainedHeight);
    case HYDROID_VIEW_CONSTRAINT_WRAP_BEHAVIOR_IN_PARENT:
      return function(params.wrapBehaviorInParent);
    case HYDROID_VIEW_CONSTRAINT_ORIENTATION: return function(params.orientation);
    case HYDROID_VIEW_CONSTRAINT_GUIDE_BEGIN: return function(params.guideBegin);
    case HYDROID_VIEW_CONSTRAINT_GUIDE_END: return function(params.guideEnd);
    case HYDROID_VIEW_CONSTRAINT_GUIDELINE_USE_RTL: return function(params.guidelineUseRtl);
    case HYDROID_VIEW_CONSTRAINT_CIRCLE_ANGLE:
    case HYDROID_VIEW_CONSTRAINT_HORIZONTAL_BIAS:
    case HYDROID_VIEW_CONSTRAINT_VERTICAL_BIAS:
    case HYDROID_VIEW_CONSTRAINT_HORIZONTAL_WEIGHT:
    case HYDROID_VIEW_CONSTRAINT_VERTICAL_WEIGHT:
    case HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_WIDTH:
    case HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_HEIGHT:
    case HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT: break;
  }
  failNoAttribute();
}

float& constraintFloat(ConstraintLayout::LayoutParams& params, hydroid_view_constraint_attr attr) {
  if (attr == HYDROID_VIEW_CONSTRAINT_CIRCLE_ANGLE) return params.circleAngle;
  if (attr == HYDROID_VIEW_CONSTRAINT_HORIZONTAL_BIAS) return params.horizontalBias;
  if (attr == HYDROID_VIEW_CONSTRAINT_VERTICAL_BIAS) return params.verticalBias;
  if (attr == HYDROID_VIEW_CONSTRAINT_HORIZONTAL_WEIGHT) return params.horizontalWeight;
  if (attr == HYDROID_VIEW_CONSTRAINT_VERTICAL_WEIGHT) return params.verticalWeight;
  if (attr == HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_WIDTH)
    return params.matchConstraintPercentWidth;
  if (attr == HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_HEIGHT)
    return params.matchConstraintPercentHeight;
  if (attr == HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT) return params.guidePercent;
  failNoAttribute();
}

ViewGroup& groupOf(hydroid_view* view) {
  if (auto* group = dynamic_cast<ViewGroup*>(&view->view())) return *group;
  failNotAGroup();
}

}  // namespace

hydroid_view_layout_params* hydroid_view_params_create(hydroid_view_params_kind kind, int32_t width,
                                                       int32_t height) noexcept {
  // Its margins are not the 0 of params that have none.
  if (kind == HYDROID_VIEW_PARAMS_GRID) {
    return handleOf(std::make_shared<GridLayout::LayoutParams>(width, height));
  }
  const hydroid_view_layout_params size{std::make_shared<LayoutParams>(width, height)};
  return hydroid_view_params_convert(kind, &size);
}

hydroid_view_layout_params* hydroid_view_params_convert(
    hydroid_view_params_kind kind, const hydroid_view_layout_params* source) noexcept {
  const LayoutParams& from = *source->value;
  switch (kind) {
    case HYDROID_VIEW_PARAMS_PLAIN:
      return handleOf(std::make_shared<LayoutParams>(from.width, from.height));
    case HYDROID_VIEW_PARAMS_MARGIN: return handleOf(std::make_shared<MarginLayoutParams>(from));
    case HYDROID_VIEW_PARAMS_FRAME:
      return handleOf(std::make_shared<FrameLayout::LayoutParams>(from));
    case HYDROID_VIEW_PARAMS_LINEAR:
      return handleOf(std::make_shared<LinearLayout::LayoutParams>(from));
    case HYDROID_VIEW_PARAMS_RELATIVE:
      return handleOf(std::make_shared<RelativeLayout::LayoutParams>(from));
    case HYDROID_VIEW_PARAMS_TABLE:
      return handleOf(std::make_shared<TableLayout::LayoutParams>(from));
    case HYDROID_VIEW_PARAMS_TABLE_ROW:
      return handleOf(std::make_shared<TableRow::LayoutParams>(from));
    case HYDROID_VIEW_PARAMS_GRID:
      return handleOf(std::make_shared<GridLayout::LayoutParams>(from));
    case HYDROID_VIEW_PARAMS_CONSTRAINT:
      return handleOf(std::make_shared<ConstraintLayout::LayoutParams>(from));
  }
  failNoKind();
}

void hydroid_view_params_destroy(hydroid_view_layout_params* params) noexcept { delete params; }

hydroid_view_params_kind hydroid_view_params_get_kind(
    const hydroid_view_layout_params* params) noexcept {
  const LayoutParams* value = params->value.get();
  if (dynamic_cast<const TableLayout::LayoutParams*>(value)) return HYDROID_VIEW_PARAMS_TABLE;
  if (dynamic_cast<const TableRow::LayoutParams*>(value)) return HYDROID_VIEW_PARAMS_TABLE_ROW;
  if (dynamic_cast<const LinearLayout::LayoutParams*>(value)) return HYDROID_VIEW_PARAMS_LINEAR;
  if (dynamic_cast<const RelativeLayout::LayoutParams*>(value)) return HYDROID_VIEW_PARAMS_RELATIVE;
  if (dynamic_cast<const GridLayout::LayoutParams*>(value)) return HYDROID_VIEW_PARAMS_GRID;
  if (dynamic_cast<const FrameLayout::LayoutParams*>(value)) return HYDROID_VIEW_PARAMS_FRAME;
  if (dynamic_cast<const ConstraintLayout::LayoutParams*>(value))
    return HYDROID_VIEW_PARAMS_CONSTRAINT;
  return value->asMargin() ? HYDROID_VIEW_PARAMS_MARGIN : HYDROID_VIEW_PARAMS_PLAIN;
}

bool hydroid_view_params_same(const hydroid_view_layout_params* a,
                              const hydroid_view_layout_params* b) noexcept {
  return a->value == b->value;
}

int32_t hydroid_view_params_get_int(const hydroid_view_layout_params* params,
                                    hydroid_view_params_attr attr) noexcept {
  LayoutParams& value = *params->value;
  switch (attr) {
    case HYDROID_VIEW_PARAMS_WIDTH: return value.width;
    case HYDROID_VIEW_PARAMS_HEIGHT: return value.height;
    case HYDROID_VIEW_PARAMS_LEFT_MARGIN: return as<MarginLayoutParams>(value).leftMargin;
    case HYDROID_VIEW_PARAMS_TOP_MARGIN: return as<MarginLayoutParams>(value).topMargin;
    case HYDROID_VIEW_PARAMS_RIGHT_MARGIN: return as<MarginLayoutParams>(value).rightMargin;
    case HYDROID_VIEW_PARAMS_BOTTOM_MARGIN: return as<MarginLayoutParams>(value).bottomMargin;
    case HYDROID_VIEW_PARAMS_MARGIN_START: return as<MarginLayoutParams>(value).getMarginStart();
    case HYDROID_VIEW_PARAMS_MARGIN_END: return as<MarginLayoutParams>(value).getMarginEnd();
    case HYDROID_VIEW_PARAMS_GRAVITY:
      if (const auto* frame = dynamic_cast<FrameLayout::LayoutParams*>(&value)) {
        return frame->gravity;
      }
      return as<LinearLayout::LayoutParams>(value).gravity;
    case HYDROID_VIEW_PARAMS_COLUMN: return as<TableRow::LayoutParams>(value).column;
    case HYDROID_VIEW_PARAMS_SPAN: return as<TableRow::LayoutParams>(value).span;
    case HYDROID_VIEW_PARAMS_ALIGN_WITH_PARENT:
      return as<RelativeLayout::LayoutParams>(value).alignWithParent;
    case HYDROID_VIEW_PARAMS_WEIGHT: break;
  }
  failNoAttribute();
}

void hydroid_view_params_set_margins(hydroid_view_layout_params* params, int32_t left, int32_t top,
                                     int32_t right, int32_t bottom) noexcept {
  as<MarginLayoutParams>(*params->value).setMargins(left, top, right, bottom);
}

void hydroid_view_params_set_int(hydroid_view_layout_params* params, hydroid_view_params_attr attr,
                                 int32_t value) noexcept {
  LayoutParams& to = *params->value;
  switch (attr) {
    case HYDROID_VIEW_PARAMS_WIDTH: to.width = value; return;
    case HYDROID_VIEW_PARAMS_HEIGHT: to.height = value; return;
    case HYDROID_VIEW_PARAMS_LEFT_MARGIN: as<MarginLayoutParams>(to).leftMargin = value; return;
    case HYDROID_VIEW_PARAMS_TOP_MARGIN: as<MarginLayoutParams>(to).topMargin = value; return;
    case HYDROID_VIEW_PARAMS_RIGHT_MARGIN: as<MarginLayoutParams>(to).rightMargin = value; return;
    case HYDROID_VIEW_PARAMS_BOTTOM_MARGIN: as<MarginLayoutParams>(to).bottomMargin = value; return;
    case HYDROID_VIEW_PARAMS_MARGIN_START: as<MarginLayoutParams>(to).setMarginStart(value); return;
    case HYDROID_VIEW_PARAMS_MARGIN_END: as<MarginLayoutParams>(to).setMarginEnd(value); return;
    case HYDROID_VIEW_PARAMS_GRAVITY:
      if (auto* frame = dynamic_cast<FrameLayout::LayoutParams*>(&to)) {
        frame->gravity = value;
      } else if (auto* grid = dynamic_cast<GridLayout::LayoutParams*>(&to)) {
        grid->setGravity(value);
      } else {
        as<LinearLayout::LayoutParams>(to).gravity = value;
      }
      return;
    case HYDROID_VIEW_PARAMS_COLUMN: as<TableRow::LayoutParams>(to).column = value; return;
    case HYDROID_VIEW_PARAMS_SPAN: as<TableRow::LayoutParams>(to).span = value; return;
    case HYDROID_VIEW_PARAMS_ALIGN_WITH_PARENT:
      as<RelativeLayout::LayoutParams>(to).alignWithParent = value != 0;
      return;
    case HYDROID_VIEW_PARAMS_WEIGHT: break;
  }
  failNoAttribute();
}

float hydroid_view_params_get_float(const hydroid_view_layout_params* params,
                                    hydroid_view_params_attr attr) noexcept {
  if (attr != HYDROID_VIEW_PARAMS_WEIGHT) failNoAttribute();
  return as<LinearLayout::LayoutParams>(*params->value).weight;
}

void hydroid_view_params_set_float(hydroid_view_layout_params* params,
                                   hydroid_view_params_attr attr, float value) noexcept {
  if (attr != HYDROID_VIEW_PARAMS_WEIGHT) failNoAttribute();
  as<LinearLayout::LayoutParams>(*params->value).weight = value;
}

void hydroid_view_params_set_rule(hydroid_view_layout_params* params, int32_t rule,
                                  int32_t subject) noexcept {
  as<RelativeLayout::LayoutParams>(*params->value).addRule(ruleOf(rule), subject);
}

int32_t hydroid_view_params_get_rule(const hydroid_view_layout_params* params,
                                     int32_t rule) noexcept {
  return as<RelativeLayout::LayoutParams>(*params->value).getRule(ruleOf(rule));
}

void hydroid_view_params_set_grid_spec(hydroid_view_layout_params* params, bool column,
                                       hydroid_view_grid_spec spec) noexcept {
  auto& to = as<GridLayout::LayoutParams>(*params->value);
  (column ? to.column : to.row) = GridLayout::Spec(
      spec.start, spec.size, static_cast<GridLayout::Alignment>(spec.alignment), spec.weight);
}

hydroid_view_grid_spec hydroid_view_params_get_grid_spec(const hydroid_view_layout_params* params,
                                                         bool column) noexcept {
  const auto& from = as<GridLayout::LayoutParams>(*params->value);
  const GridLayout::Spec& spec = column ? from.column : from.row;
  return {spec.isStartDefined() ? int32_t{spec.getSpan().min} : GridLayout::kUndefined,
          spec.getSpan().size(), static_cast<int32_t>(spec.getAlignment()), spec.getWeight()};
}

int32_t hydroid_view_params_get_constraint(const hydroid_view_layout_params* params,
                                           hydroid_view_constraint_attr attr) noexcept {
  int32_t result = 0;
  withConstraint(as<ConstraintLayout::LayoutParams>(*params->value), attr,
                 [&](const auto& field) { result = static_cast<int32_t>(field); });
  return result;
}

void hydroid_view_params_set_constraint(hydroid_view_layout_params* params,
                                        hydroid_view_constraint_attr attr, int32_t value) noexcept {
  withConstraint(as<ConstraintLayout::LayoutParams>(*params->value), attr, [&](auto& field) {
    using Field = std::remove_reference_t<decltype(field)>;
    if constexpr (std::is_same_v<Field, bool>) {
      field = value != 0;
    } else {
      field = static_cast<Field>(value);
    }
  });
}

float hydroid_view_params_get_constraint_float(const hydroid_view_layout_params* params,
                                               hydroid_view_constraint_attr attr) noexcept {
  return constraintFloat(as<ConstraintLayout::LayoutParams>(*params->value), attr);
}

void hydroid_view_params_set_constraint_float(hydroid_view_layout_params* params,
                                              hydroid_view_constraint_attr attr,
                                              float value) noexcept {
  constraintFloat(as<ConstraintLayout::LayoutParams>(*params->value), attr) = value;
}

const char* hydroid_view_params_get_dimension_ratio(
    const hydroid_view_layout_params* params) noexcept {
  return as<ConstraintLayout::LayoutParams>(*params->value).dimensionRatio.c_str();
}

void hydroid_view_params_set_dimension_ratio(hydroid_view_layout_params* params,
                                             const char* ratio) noexcept {
  as<ConstraintLayout::LayoutParams>(*params->value).dimensionRatio = ratio;
}

hydroid_view* hydroid_view_create(hydroid_view_kind kind, const hydroid_view_callbacks* callbacks,
                                  void* context) noexcept {
  std::unique_ptr<hydroid_view> result = makeView(kind);
  if (callbacks) result->callbacks = *callbacks;
  result->context = context;
  return result.release();
}

void hydroid_view_destroy(hydroid_view* view) noexcept {
  view->callbacks = {};
  if (!LayoutPass::isRunning()) {
    delete view;
    return;
  }
  // It may be the one that is being measured, or above that.
  View& leaving = view->view();
  if (leaving.getParent()) leaving.getParent()->removeView(&leaving);
  if (auto* group = dynamic_cast<ViewGroup*>(&leaving)) {
    while (group->getChildCount() > 0) group->removeView(group->getChildAt(0));
  }
  LayoutPass::keep(std::shared_ptr<hydroid_view>(view));
}

int32_t hydroid_view_get_int(hydroid_view* handle, hydroid_view_attr attr) noexcept {
  View& view = handle->view();
  switch (attr) {
    case HYDROID_VIEW_VISIBILITY: return static_cast<int32_t>(view.getVisibility());
    case HYDROID_VIEW_MINIMUM_WIDTH: return view.getMinimumWidth();
    case HYDROID_VIEW_MINIMUM_HEIGHT: return view.getMinimumHeight();
    case HYDROID_VIEW_RAW_LAYOUT_DIRECTION:
      return static_cast<int32_t>(view.getRawLayoutDirection());
    case HYDROID_VIEW_ID: return view.getId();
    case HYDROID_VIEW_LAYOUT_DIRECTION: return static_cast<int32_t>(view.getLayoutDirection());
    case HYDROID_VIEW_PADDING_LEFT: return view.getPaddingLeft();
    case HYDROID_VIEW_PADDING_TOP: return view.getPaddingTop();
    case HYDROID_VIEW_PADDING_RIGHT: return view.getPaddingRight();
    case HYDROID_VIEW_PADDING_BOTTOM: return view.getPaddingBottom();
    case HYDROID_VIEW_MEASURED_WIDTH_AND_STATE: return view.getMeasuredWidthAndState();
    case HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE: return view.getMeasuredHeightAndState();
    case HYDROID_VIEW_MEASURED_STATE: return view.getMeasuredState();
    case HYDROID_VIEW_LEFT: return view.getLeft();
    case HYDROID_VIEW_TOP: return view.getTop();
    case HYDROID_VIEW_RIGHT: return view.getRight();
    case HYDROID_VIEW_BOTTOM: return view.getBottom();
    case HYDROID_VIEW_LAYOUT_REQUESTED: return view.isLayoutRequested();
    case HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN:
      return as<FrameLayout>(view).getMeasureAllChildren();
    case HYDROID_VIEW_LINEAR_ORIENTATION:
      return static_cast<int32_t>(as<LinearLayout>(view).getOrientation());
    case HYDROID_VIEW_LINEAR_GRAVITY: return as<LinearLayout>(view).getGravity();
    case HYDROID_VIEW_LINEAR_BASELINE_ALIGNED: return as<LinearLayout>(view).isBaselineAligned();
    case HYDROID_VIEW_LINEAR_BASELINE_ALIGNED_CHILD_INDEX:
      return as<LinearLayout>(view).getBaselineAlignedChildIndex();
    case HYDROID_VIEW_LINEAR_MEASURE_WITH_LARGEST_CHILD:
      return as<LinearLayout>(view).isMeasureWithLargestChildEnabled();
    case HYDROID_VIEW_LINEAR_SHOW_DIVIDERS: return as<LinearLayout>(view).getShowDividers();
    case HYDROID_VIEW_RELATIVE_GRAVITY: return as<RelativeLayout>(view).getGravity();
    case HYDROID_VIEW_RELATIVE_IGNORE_GRAVITY: return as<RelativeLayout>(view).getIgnoreGravity();
    case HYDROID_VIEW_TABLE_SHRINK_ALL: return as<TableLayout>(view).isShrinkAllColumns();
    case HYDROID_VIEW_TABLE_STRETCH_ALL: return as<TableLayout>(view).isStretchAllColumns();
    case HYDROID_VIEW_GRID_ORIENTATION:
      return static_cast<int32_t>(as<GridLayout>(view).getOrientation());
    case HYDROID_VIEW_GRID_ROW_COUNT: return as<GridLayout>(view).getRowCount();
    case HYDROID_VIEW_GRID_COLUMN_COUNT: return as<GridLayout>(view).getColumnCount();
    case HYDROID_VIEW_GRID_USE_DEFAULT_MARGINS: return as<GridLayout>(view).getUseDefaultMargins();
    case HYDROID_VIEW_GRID_DEFAULT_GAP: return as<GridLayout>(view).getDefaultGap();
    case HYDROID_VIEW_GRID_ALIGNMENT_MODE:
      return static_cast<int32_t>(as<GridLayout>(view).getAlignmentMode());
    case HYDROID_VIEW_GRID_ROW_ORDER_PRESERVED: return as<GridLayout>(view).isRowOrderPreserved();
    case HYDROID_VIEW_GRID_COLUMN_ORDER_PRESERVED:
      return as<GridLayout>(view).isColumnOrderPreserved();
    case HYDROID_VIEW_CONSTRAINT_MIN_WIDTH: return as<ConstraintLayout>(view).getMinWidth();
    case HYDROID_VIEW_CONSTRAINT_MIN_HEIGHT: return as<ConstraintLayout>(view).getMinHeight();
    case HYDROID_VIEW_CONSTRAINT_MAX_WIDTH: return as<ConstraintLayout>(view).getMaxWidth();
    case HYDROID_VIEW_CONSTRAINT_MAX_HEIGHT: return as<ConstraintLayout>(view).getMaxHeight();
    case HYDROID_VIEW_PLACEHOLDER_CONTENT_ID: return as<Placeholder>(view).getContentId();
    case HYDROID_VIEW_PLACEHOLDER_EMPTY_VISIBILITY:
      return static_cast<int32_t>(as<Placeholder>(view).getEmptyVisibility());
    case HYDROID_VIEW_BARRIER_TYPE: return static_cast<int32_t>(as<Barrier>(view).getType());
    case HYDROID_VIEW_BARRIER_ALLOWS_GONE_WIDGET: return as<Barrier>(view).getAllowsGoneWidget();
    case HYDROID_VIEW_BARRIER_MARGIN: return as<Barrier>(view).getMargin();
    case HYDROID_VIEW_LINEAR_WEIGHT_SUM: break;
  }
  failNoAttribute();
}

void hydroid_view_set_int(hydroid_view* handle, hydroid_view_attr attr, int32_t value) noexcept {
  View& view = handle->view();
  switch (attr) {
    case HYDROID_VIEW_VISIBILITY: view.setVisibility(static_cast<Visibility>(value)); return;
    case HYDROID_VIEW_MINIMUM_WIDTH: view.setMinimumWidth(value); return;
    case HYDROID_VIEW_MINIMUM_HEIGHT: view.setMinimumHeight(value); return;
    case HYDROID_VIEW_RAW_LAYOUT_DIRECTION:
      view.setLayoutDirection(static_cast<LayoutDirection>(value));
      return;
    case HYDROID_VIEW_ID: view.setId(value); return;
    case HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN:
      as<FrameLayout>(view).setMeasureAllChildren(value != 0);
      return;
    case HYDROID_VIEW_LINEAR_ORIENTATION:
      as<LinearLayout>(view).setOrientation(static_cast<LinearLayout::Orientation>(value));
      return;
    case HYDROID_VIEW_LINEAR_GRAVITY: as<LinearLayout>(view).setGravity(value); return;
    case HYDROID_VIEW_LINEAR_BASELINE_ALIGNED:
      as<LinearLayout>(view).setBaselineAligned(value != 0);
      return;
    case HYDROID_VIEW_LINEAR_BASELINE_ALIGNED_CHILD_INDEX:
      as<LinearLayout>(view).setBaselineAlignedChildIndex(value);
      return;
    case HYDROID_VIEW_LINEAR_MEASURE_WITH_LARGEST_CHILD:
      as<LinearLayout>(view).setMeasureWithLargestChildEnabled(value != 0);
      return;
    case HYDROID_VIEW_LINEAR_SHOW_DIVIDERS: as<LinearLayout>(view).setShowDividers(value); return;
    case HYDROID_VIEW_RELATIVE_GRAVITY: as<RelativeLayout>(view).setGravity(value); return;
    case HYDROID_VIEW_RELATIVE_IGNORE_GRAVITY:
      as<RelativeLayout>(view).setIgnoreGravity(value);
      return;
    case HYDROID_VIEW_TABLE_SHRINK_ALL:
      as<TableLayout>(view).setShrinkAllColumns(value != 0);
      return;
    case HYDROID_VIEW_TABLE_STRETCH_ALL:
      as<TableLayout>(view).setStretchAllColumns(value != 0);
      return;
    case HYDROID_VIEW_GRID_ORIENTATION:
      as<GridLayout>(view).setOrientation(static_cast<GridLayout::Orientation>(value));
      return;
    case HYDROID_VIEW_GRID_ROW_COUNT: as<GridLayout>(view).setRowCount(value); return;
    case HYDROID_VIEW_GRID_COLUMN_COUNT: as<GridLayout>(view).setColumnCount(value); return;
    case HYDROID_VIEW_GRID_USE_DEFAULT_MARGINS:
      as<GridLayout>(view).setUseDefaultMargins(value != 0);
      return;
    case HYDROID_VIEW_GRID_DEFAULT_GAP: as<GridLayout>(view).setDefaultGap(value); return;
    case HYDROID_VIEW_GRID_ALIGNMENT_MODE:
      as<GridLayout>(view).setAlignmentMode(static_cast<GridLayout::AlignmentMode>(value));
      return;
    case HYDROID_VIEW_GRID_ROW_ORDER_PRESERVED:
      as<GridLayout>(view).setRowOrderPreserved(value != 0);
      return;
    case HYDROID_VIEW_GRID_COLUMN_ORDER_PRESERVED:
      as<GridLayout>(view).setColumnOrderPreserved(value != 0);
      return;
    case HYDROID_VIEW_CONSTRAINT_MIN_WIDTH: as<ConstraintLayout>(view).setMinWidth(value); return;
    case HYDROID_VIEW_CONSTRAINT_MIN_HEIGHT: as<ConstraintLayout>(view).setMinHeight(value); return;
    case HYDROID_VIEW_CONSTRAINT_MAX_WIDTH: as<ConstraintLayout>(view).setMaxWidth(value); return;
    case HYDROID_VIEW_CONSTRAINT_MAX_HEIGHT: as<ConstraintLayout>(view).setMaxHeight(value); return;
    case HYDROID_VIEW_PLACEHOLDER_CONTENT_ID: as<Placeholder>(view).setContentId(value); return;
    case HYDROID_VIEW_PLACEHOLDER_EMPTY_VISIBILITY:
      as<Placeholder>(view).setEmptyVisibility(static_cast<Visibility>(value));
      return;
    case HYDROID_VIEW_BARRIER_TYPE:
      as<Barrier>(view).setType(static_cast<Barrier::Type>(value));
      return;
    case HYDROID_VIEW_BARRIER_ALLOWS_GONE_WIDGET:
      as<Barrier>(view).setAllowsGoneWidget(value != 0);
      return;
    case HYDROID_VIEW_BARRIER_MARGIN: as<Barrier>(view).setMargin(value); return;
    case HYDROID_VIEW_LAYOUT_DIRECTION:
    case HYDROID_VIEW_PADDING_LEFT:
    case HYDROID_VIEW_PADDING_TOP:
    case HYDROID_VIEW_PADDING_RIGHT:
    case HYDROID_VIEW_PADDING_BOTTOM:
    case HYDROID_VIEW_MEASURED_WIDTH_AND_STATE:
    case HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE:
    case HYDROID_VIEW_MEASURED_STATE:
    case HYDROID_VIEW_LEFT:
    case HYDROID_VIEW_TOP:
    case HYDROID_VIEW_RIGHT:
    case HYDROID_VIEW_BOTTOM:
    case HYDROID_VIEW_LAYOUT_REQUESTED:
    case HYDROID_VIEW_LINEAR_WEIGHT_SUM: break;
  }
  failNoAttribute();
}

float hydroid_view_get_float(hydroid_view* view, hydroid_view_attr attr) noexcept {
  if (attr != HYDROID_VIEW_LINEAR_WEIGHT_SUM) failNoAttribute();
  return as<LinearLayout>(view->view()).getWeightSum();
}

void hydroid_view_set_float(hydroid_view* view, hydroid_view_attr attr, float value) noexcept {
  if (attr != HYDROID_VIEW_LINEAR_WEIGHT_SUM) failNoAttribute();
  as<LinearLayout>(view->view()).setWeightSum(value);
}

void hydroid_view_set_padding(hydroid_view* view, int32_t left, int32_t top, int32_t right,
                              int32_t bottom) noexcept {
  view->view().setPadding(left, top, right, bottom);
}

void hydroid_view_set_padding_relative(hydroid_view* view, int32_t start, int32_t top, int32_t end,
                                       int32_t bottom) noexcept {
  view->view().setPaddingRelative(start, top, end, bottom);
}

void hydroid_view_linear_set_divider_size(hydroid_view* view, int32_t width,
                                          int32_t height) noexcept {
  as<LinearLayout>(view->view()).setDividerSize(width, height);
}

void hydroid_view_table_set_column(hydroid_view* view, hydroid_view_table_column what,
                                   int32_t column, bool value) noexcept {
  auto& table = as<TableLayout>(view->view());
  switch (what) {
    case HYDROID_VIEW_TABLE_COLLAPSED: return table.setColumnCollapsed(column, value);
    case HYDROID_VIEW_TABLE_SHRINKABLE: return table.setColumnShrinkable(column, value);
    case HYDROID_VIEW_TABLE_STRETCHABLE: return table.setColumnStretchable(column, value);
  }
  failNoAttribute();
}

bool hydroid_view_table_get_column(hydroid_view* view, hydroid_view_table_column what,
                                   int32_t column) noexcept {
  const auto& table = as<TableLayout>(view->view());
  switch (what) {
    case HYDROID_VIEW_TABLE_COLLAPSED: return table.isColumnCollapsed(column);
    case HYDROID_VIEW_TABLE_SHRINKABLE: return table.isColumnShrinkable(column);
    case HYDROID_VIEW_TABLE_STRETCHABLE: return table.isColumnStretchable(column);
  }
  failNoAttribute();
}

void hydroid_view_flow_set_int(hydroid_view* view, hydroid_view_flow_attr attr,
                               int32_t value) noexcept {
  auto& flow = as<Flow>(view->view());
  std::optional<Flow::ChainStyle> style;
  if (value != -1) style = static_cast<Flow::ChainStyle>(value);
  switch (attr) {
    case HYDROID_VIEW_FLOW_ORIENTATION:
      return flow.setOrientation(static_cast<Flow::Orientation>(value));
    case HYDROID_VIEW_FLOW_WRAP_MODE: return flow.setWrapMode(static_cast<Flow::WrapMode>(value));
    case HYDROID_VIEW_FLOW_HORIZONTAL_ALIGN:
      return flow.setHorizontalAlign(static_cast<Flow::HorizontalAlign>(value));
    case HYDROID_VIEW_FLOW_VERTICAL_ALIGN:
      return flow.setVerticalAlign(static_cast<Flow::VerticalAlign>(value));
    case HYDROID_VIEW_FLOW_HORIZONTAL_GAP: return flow.setHorizontalGap(value);
    case HYDROID_VIEW_FLOW_VERTICAL_GAP: return flow.setVerticalGap(value);
    case HYDROID_VIEW_FLOW_MAX_ELEMENTS_WRAP: return flow.setMaxElementsWrap(value);
    case HYDROID_VIEW_FLOW_HORIZONTAL_STYLE:
      return flow.setHorizontalStyle(static_cast<Flow::ChainStyle>(value));
    case HYDROID_VIEW_FLOW_VERTICAL_STYLE:
      return flow.setVerticalStyle(static_cast<Flow::ChainStyle>(value));
    case HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_STYLE: return flow.setFirstHorizontalStyle(style);
    case HYDROID_VIEW_FLOW_FIRST_VERTICAL_STYLE: return flow.setFirstVerticalStyle(style);
    case HYDROID_VIEW_FLOW_LAST_HORIZONTAL_STYLE: return flow.setLastHorizontalStyle(style);
    case HYDROID_VIEW_FLOW_LAST_VERTICAL_STYLE: return flow.setLastVerticalStyle(style);
    case HYDROID_VIEW_FLOW_HORIZONTAL_BIAS:
    case HYDROID_VIEW_FLOW_VERTICAL_BIAS:
    case HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_BIAS:
    case HYDROID_VIEW_FLOW_FIRST_VERTICAL_BIAS:
    case HYDROID_VIEW_FLOW_LAST_HORIZONTAL_BIAS:
    case HYDROID_VIEW_FLOW_LAST_VERTICAL_BIAS: break;
  }
  failNoAttribute();
}

void hydroid_view_flow_set_float(hydroid_view* view, hydroid_view_flow_attr attr,
                                 float value) noexcept {
  auto& flow = as<Flow>(view->view());
  if (attr == HYDROID_VIEW_FLOW_HORIZONTAL_BIAS) return flow.setHorizontalBias(value);
  if (attr == HYDROID_VIEW_FLOW_VERTICAL_BIAS) return flow.setVerticalBias(value);
  if (attr == HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_BIAS) return flow.setFirstHorizontalBias(value);
  if (attr == HYDROID_VIEW_FLOW_FIRST_VERTICAL_BIAS) return flow.setFirstVerticalBias(value);
  if (attr == HYDROID_VIEW_FLOW_LAST_HORIZONTAL_BIAS) return flow.setLastHorizontalBias(value);
  if (attr == HYDROID_VIEW_FLOW_LAST_VERTICAL_BIAS) return flow.setLastVerticalBias(value);
  failNoAttribute();
}

void hydroid_view_helper_set_referenced_ids(hydroid_view* view, const int32_t* ids,
                                            int32_t count) noexcept {
  auto& helper = as<ConstraintHelper>(view->view());
  helper.setReferencedIds(ids ? std::vector<int32_t>(ids, ids + count) : std::vector<int32_t>());
}

void hydroid_view_set_inherited_layout_direction(hydroid_view* view, bool rtl) noexcept {
  view->view().setInheritedLayoutDirection(directionOf(rtl));
}

void hydroid_view_set_locale_layout_direction(bool rtl) noexcept {
  View::setLocaleLayoutDirection(directionOf(rtl));
}

void hydroid_view_measure(hydroid_view* view, int32_t width_spec, int32_t height_spec) noexcept {
  view->view().measure(specOf(width_spec), specOf(height_spec));
}

void hydroid_view_layout(hydroid_view* view, int32_t left, int32_t top, int32_t right,
                         int32_t bottom) noexcept {
  view->view().layout(left, top, right, bottom);
}

void hydroid_view_request_layout(hydroid_view* view) noexcept { view->view().requestLayout(); }

void hydroid_view_force_layout(hydroid_view* view) noexcept { view->view().forceLayout(); }

int32_t hydroid_view_get_baseline(hydroid_view* view) noexcept {
  return view->view().getBaseline();
}

void hydroid_view_set_measured_dimension(hydroid_view* view, int32_t width,
                                         int32_t height) noexcept {
  view->setMeasured(width, height);
}

void hydroid_view_base_on_measure(hydroid_view* view, int32_t width_spec,
                                  int32_t height_spec) noexcept {
  view->baseOnMeasure(specOf(width_spec), specOf(height_spec));
}

void hydroid_view_base_on_layout(hydroid_view* view, bool changed, int32_t left, int32_t top,
                                 int32_t right, int32_t bottom) noexcept {
  view->baseOnLayout(changed, left, top, right, bottom);
}

int32_t hydroid_view_base_get_baseline(hydroid_view* view) noexcept {
  return view->baseGetBaseline();
}

hydroid_view_layout_params* hydroid_view_get_layout_params(const hydroid_view* view) noexcept {
  const auto& params = view->view().getLayoutParams();
  return params ? handleOf(params) : nullptr;
}

void hydroid_view_set_layout_params(hydroid_view* view,
                                    const hydroid_view_layout_params* params) noexcept {
  view->view().setLayoutParams(params->value);
}

void hydroid_view_group_add(hydroid_view* group, hydroid_view* child, int32_t index) noexcept {
  groupOf(group).addView(&child->view(), index);
}

void hydroid_view_group_remove(hydroid_view* group, hydroid_view* child) noexcept {
  groupOf(group).removeView(&child->view());
}

hydroid_view_layout_params* hydroid_view_group_generate_default_params(
    hydroid_view* group) noexcept {
  return handleOf(group->defaultParams());
}

hydroid_view_layout_params* hydroid_view_group_generate_params(
    hydroid_view* group, const hydroid_view_layout_params* source) noexcept {
  return handleOf(group->paramsFrom(source->value));
}

bool hydroid_view_group_check_params(const hydroid_view* group,
                                     const hydroid_view_layout_params* params) noexcept {
  return group->checkParams(*params->value);
}

void hydroid_view_group_measure_child(hydroid_view* group, hydroid_view* child, int32_t width_spec,
                                      int32_t height_spec) noexcept {
  group->measureOne(child->view(), specOf(width_spec), specOf(height_spec));
}

void hydroid_view_group_measure_child_with_margins(hydroid_view* group, hydroid_view* child,
                                                   int32_t width_spec, int32_t width_used,
                                                   int32_t height_spec,
                                                   int32_t height_used) noexcept {
  group->measureOneWithMargins(child->view(), specOf(width_spec), width_used, specOf(height_spec),
                               height_used);
}

int32_t hydroid_view_group_child_measure_spec(int32_t spec, int32_t padding,
                                              int32_t dimension) noexcept {
  return ViewGroup::getChildMeasureSpec(specOf(spec), padding, dimension).bits();
}
