// Copyright (C) 2015 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ConstraintLayout of ConstraintLayout 2.2.2.

#include "hydroid/view/ConstraintLayout.h"

#include <algorithm>
#include <unordered_map>
#include <utility>

#include "PlacedChildren.h"
#include "constraint/ConstraintWidgetContainer.h"
#include "constraint/Guideline.h"
#include "constraint/HelperWidget.h"
#include "constraint/VirtualLayout.h"
#include "hydroid/view/ConstraintHelper.h"
#include "hydroid/view/Guideline.h"
#include "hydroid/view/Placeholder.h"

namespace hydroid::view {

using constraint::Behaviour;
using constraint::ConstraintAnchor;
using constraint::ConstraintWidget;
using constraint::ConstraintWidgetContainer;
using constraint::kHorizontal;
using constraint::kVertical;
using constraint::MatchStyle;
using constraint::Measure;
using constraint::PerOrientation;

namespace {

// Whether a view that was measured with `last` to `size` would come to the same with `spec`.
bool isSimilarSpec(MeasureSpec last, MeasureSpec spec, Int size) {
  if (last == spec) return true;
  return spec.mode() == MeasureSpec::Mode::Exactly && last.mode() != MeasureSpec::Mode::Exactly &&
         size == spec.size();
}

// What the width or the height of the params is for the widget.
void applySize(ConstraintWidget& widget, size_t orientation, int32_t size, bool constrained,
               ConstraintLayout::MatchConstraint match, int32_t min, int32_t max, float percent,
               int32_t startMargin, int32_t endMargin) {
  using Match = ConstraintLayout::MatchConstraint;
  Behaviour& behaviour = widget.behaviour[orientation];
  if (size == LayoutParams::kMatchParent) {
    behaviour = constrained ? Behaviour::MatchConstraint : Behaviour::MatchParent;
    widget.begin(orientation).margin = startMargin;
    widget.end(orientation).margin = endMargin;
  } else if (size == LayoutParams::kWrapContent) {
    behaviour = constrained ? Behaviour::MatchConstraint : Behaviour::WrapContent;
    if (constrained && match == Match::Spread) match = Match::Wrap;
  } else if (size == ConstraintLayout::LayoutParams::kMatchConstraint) {
    behaviour = Behaviour::MatchConstraint;
  } else {
    behaviour = Behaviour::Fixed;
    widget.setSize(orientation, size);
  }
  widget.setMatchStyle(orientation, static_cast<MatchStyle>(match), min, max, percent);
}

}  // namespace

ConstraintLayout::LayoutParams::LayoutParams(const view::LayoutParams& source)
    : MarginLayoutParams(source) {
  if (const auto* same = dynamic_cast<const LayoutParams*>(&source)) *this = *same;
}

void ConstraintLayout::LayoutParams::resolveLayoutDirection(LayoutDirection direction) {
  const int32_t originalLeftMargin = leftMargin;
  const int32_t originalRightMargin = rightMargin;
  MarginLayoutParams::resolveLayoutDirection(direction);
  const bool isRtl = getLayoutDirection() == LayoutDirection::Rtl;

  resolvedLeftToLeft_ = kUnset;
  resolvedLeftToRight_ = kUnset;
  resolvedRightToLeft_ = kUnset;
  resolvedRightToRight_ = kUnset;
  resolvedGoneLeftMargin_ = goneLeftMargin;
  resolvedGoneRightMargin_ = goneRightMargin;
  resolvedHorizontalBias_ = horizontalBias;
  resolvedGuideBegin_ = guideBegin;
  resolvedGuideEnd_ = guideEnd;
  resolvedGuidePercent_ = guidePercent;

  const bool isRelative =
      startToEnd != kUnset || startToStart != kUnset || endToStart != kUnset || endToEnd != kUnset;
  if (isRtl) {
    if (startToEnd != kUnset) {
      resolvedRightToLeft_ = startToEnd;
    } else {
      resolvedRightToRight_ = startToStart;
    }
    resolvedLeftToRight_ = endToStart;
    resolvedLeftToLeft_ = endToEnd;
    if (goneStartMargin != kGoneUnset) resolvedGoneRightMargin_ = goneStartMargin;
    if (goneEndMargin != kGoneUnset) resolvedGoneLeftMargin_ = goneEndMargin;
    if (isRelative) resolvedHorizontalBias_ = 1 - horizontalBias;
    if (orientation == kVertical && guidelineUseRtl) {
      if (guidePercent != kUnset) {
        resolvedGuidePercent_ = 1 - guidePercent;
      } else if (guideBegin != kUnset) {
        resolvedGuideEnd_ = guideBegin;
        resolvedGuideBegin_ = kUnset;
      } else if (guideEnd != kUnset) {
        resolvedGuideBegin_ = guideEnd;
        resolvedGuideEnd_ = kUnset;
      }
    }
  } else {
    resolvedLeftToRight_ = startToEnd;
    resolvedLeftToLeft_ = startToStart;
    resolvedRightToLeft_ = endToStart;
    resolvedRightToRight_ = endToEnd;
    if (goneStartMargin != kGoneUnset) resolvedGoneLeftMargin_ = goneStartMargin;
    if (goneEndMargin != kGoneUnset) resolvedGoneRightMargin_ = goneEndMargin;
  }
  if (isRelative) return;

  if (rightToLeft != kUnset) {
    resolvedRightToLeft_ = rightToLeft;
  } else {
    resolvedRightToRight_ = rightToRight;
  }
  if (leftToLeft != kUnset) {
    resolvedLeftToLeft_ = leftToLeft;
  } else {
    resolvedLeftToRight_ = leftToRight;
  }
  // Of a start and an end margin with only one set, the other one takes away the left or the right
  // margin, which counts for these connections though.
  const bool hasRight = rightToLeft != kUnset || rightToRight != kUnset;
  const bool hasLeft = leftToLeft != kUnset || leftToRight != kUnset;
  if (hasRight && rightMargin <= 0 && originalRightMargin > 0) rightMargin = originalRightMargin;
  if (hasLeft && leftMargin <= 0 && originalLeftMargin > 0) leftMargin = originalLeftMargin;
}

class ConstraintLayout::Solver final : public constraint::Measurer {
 public:
  explicit Solver(ConstraintLayout& layout) : layout_(layout), container_(*this) {}
  ~Solver() override;

  void add(View& view);
  void remove(View& view);

  void solve(MeasureSpec widthSpec, MeasureSpec heightSpec);
  void layoutChildren();
  // With the padding, and kMeasuredStateTooSmall.
  Int getMeasured(size_t orientation) const;
  bool isSolving() const { return solving_; }

  void measure(ConstraintWidget& widget, Measure& measure) override;
  void didMeasures() override;

 private:
  struct Child {
    // Null where the helper has one.
    std::unique_ptr<ConstraintWidget> ownWidget;
    std::shared_ptr<ConstraintWidget> helperWidget;
    // Null, as these two are for a view of another kind, once the child has left.
    ConstraintHelper* helper = nullptr;
    Placeholder* placeholder = nullptr;
    bool isGuideline = false;
    bool attached = false;

    ConstraintWidget& widget() const { return ownWidget ? *ownWidget : *helperWidget; }
  };
  using Children = std::unordered_map<const View*, Child>;

  // While one of these is there, the widgets of children that leave stay in the container.
  class Running {
   public:
    explicit Running(Solver& solver) : solver_(solver) { ++solver_.running_; }
    ~Running() {
      if (--solver_.running_ > 0) return;
      for (Children::node_type& node : solver_.removed_) solver_.forget(node.mapped());
      solver_.removed_.clear();
    }
    Running(const Running&) = delete;
    Running& operator=(const Running&) = delete;

   private:
    Solver& solver_;
  };

  using Side = ConstraintAnchor::Type;

  static std::unique_ptr<ConstraintWidget> makeWidget(bool guideline) {
    if (guideline) return std::make_unique<constraint::Guideline>();
    return std::make_unique<ConstraintWidget>();
  }

  void forget(const Child& child) {
    ConstraintWidget& widget = child.widget();
    if (widget.parent == &container_) container_.forget(widget);
  }

  Child& childOf(const View& view) { return children_.at(&view); }
  // Those that a child adds meanwhile are for the next time.
  template <typename Function>
  void forEach(Function function) {
    const PlacedChildren children(layout_);
    for (int32_t i = 0; i < children.size(); i++) {
      if (View* view = children[i]) function(*view, childOf(*view));
    }
  }

  bool isDirty() const;
  void rebuild();
  void prepareHelper(ConstraintHelper& helper);
  void preparePlaceholder(Placeholder& placeholder);
  void applyParams(const View& view, const Child& child);
  void connectAll(ConstraintWidget& widget, const LayoutParams& params);
  bool connect(ConstraintWidget& widget, Side from, int32_t id, Side to, int32_t margin,
               int32_t goneMargin);
  bool connectBaseline(ConstraintWidget& widget, const LayoutParams& params, int32_t id, Side to);
  ConstraintWidget* targetOf(int32_t id);

  void setOwnSize();
  MeasureSpec specOf(const ConstraintWidget& widget, const Child& child, const View& view,
                     const Measure& measure, size_t orientation) const;

  ConstraintLayout& layout_;
  ConstraintWidgetContainer container_;
  Children children_;
  // Those that have left since the solver started. Nodes, as it has references to them.
  std::vector<Children::node_type> removed_;
  int running_ = 0;
  bool solving_ = false;
  std::unordered_map<int32_t, View*> ids_;
  // A child was added or removed since the constraints were made.
  bool changed_ = false;

  PerOrientation<MeasureSpec> specs_{};
  PerOrientation<Int> padding_{};
};

ConstraintLayout::Solver::~Solver() {
  for (const auto& [view, child] : children_) {
    if (child.placeholder) child.placeholder->content_ = nullptr;
  }
}

void ConstraintLayout::Solver::add(View& view) {
  Child child;
  child.helper = dynamic_cast<ConstraintHelper*>(&view);
  child.placeholder = dynamic_cast<Placeholder*>(&view);
  child.isGuideline = dynamic_cast<Guideline*>(&view) != nullptr;
  if (child.helper) child.helperWidget = child.helper->widget_;
  if (!child.helperWidget) child.ownWidget = makeWidget(child.isGuideline);
  children_[&view] = std::move(child);
  changed_ = true;
}

void ConstraintLayout::Solver::remove(View& view) {
  // A view that is being destroyed is not one any more.
  if (auto* placeholder = dynamic_cast<Placeholder*>(&view)) placeholder->content_ = nullptr;
  Children::node_type node = children_.extract(&view);
  for (const auto& [other, child] : children_) {
    if (child.placeholder && child.placeholder->content_ == &view) {
      child.placeholder->content_ = nullptr;
    }
  }
  changed_ = true;
  // It may come to another layout. The widget it had is still connected to those here, which that
  // layout must not use, nor change as they are being solved.
  auto* helper = dynamic_cast<ConstraintHelper*>(&view);
  if (helper && helper->widget_) helper->widget_ = helper->widget_->makeSame();
  if (running_ == 0) {
    forget(node.mapped());
    return;
  }

  const auto id = std::find_if(ids_.begin(), ids_.end(),
                               [&view](const auto& entry) { return entry.second == &view; });
  if (id != ids_.end()) ids_.erase(id);
  Child& child = node.mapped();
  child.widget().view = nullptr;
  child.helper = nullptr;
  child.placeholder = nullptr;
  removed_.push_back(std::move(node));
}

void ConstraintLayout::Solver::solve(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  const Running running(*this);
  struct Solving {
    bool& solving;
    explicit Solving(bool& flag) : solving(flag) { solving = true; }
    ~Solving() { solving = false; }
  } const solving(solving_);
  forEach([](View&, Child& child) {
    if (std::exchange(child.attached, true)) return;
    if (child.helper) child.helper->onAttached();
  });
  if (isDirty()) {
    rebuild();
  } else {
    forEach([](View&, Child& child) {
      if (auto* virtualLayout = child.widget().asVirtualLayout())
        virtualLayout->restoreConnections();
    });
  }

  specs_ = {widthSpec, heightSpec};
  const Int paddingLeft = max(0, layout_.getPaddingLeft());
  const Int paddingTop = max(0, layout_.getPaddingTop());
  padding_ = {paddingLeft + max(0, layout_.getPaddingRight()),
              paddingTop + max(0, layout_.getPaddingBottom())};
  setOwnSize();
  container_.measure(paddingLeft, paddingTop);
}

bool ConstraintLayout::Solver::isDirty() const {
  if (changed_ || container_.isRtl != layout_.isLayoutRtl()) return true;
  for (int32_t i = 0; i < layout_.getChildCount(); i++) {
    if (layout_.getChildAt(i)->isLayoutRequested()) return true;
  }
  return false;
}

void ConstraintLayout::Solver::rebuild() {
  changed_ = false;
  container_.isRtl = layout_.isLayoutRtl();
  container_.removeAllChildren();
  ids_.clear();
  forEach([this](View& view, Child& child) {
    const bool guideline = child.isGuideline || paramsOf(view).isGuideline();
    if (child.ownWidget && guideline != (child.ownWidget->asGuideline() != nullptr)) {
      child.ownWidget = makeWidget(guideline);
    }
    ConstraintWidget& widget = child.widget();
    widget.reset();
    widget.hasBaseline = false;
    widget.inPlaceholder = false;
    widget.view = &view;
    // Before others are connected to it, as which of its anchors are there depends on it.
    if (constraint::Guideline* line = widget.asGuideline()) {
      line->setOrientation(paramsOf(view).orientation);
    }
    ids_[view.getId()] = &view;
  });
  forEach([this](View&, Child& child) {
    if (child.helper) prepareHelper(*child.helper);
  });
  forEach([this](View&, Child& child) {
    if (child.placeholder) preparePlaceholder(*child.placeholder);
  });
  forEach([this](View& view, Child& child) {
    container_.add(child.widget());
    applyParams(view, child);
  });
}

void ConstraintLayout::Solver::prepareHelper(ConstraintHelper& helper) {
  helper.updatePreLayout(container_.isRtl);
  if (!helper.widget_) return;
  helper.widget_->widgets.clear();
  for (const int32_t id : helper.ids_) {
    const auto found = ids_.find(id);
    if (found != ids_.end()) helper.widget_->add(&childOf(*found->second).widget());
  }
  helper.widget_->updateConstraints();
}

void ConstraintLayout::Solver::preparePlaceholder(Placeholder& placeholder) {
  placeholder.content_ = nullptr;
  if (placeholder.contentId_ == kNoId) {
    placeholder.setVisibility(placeholder.emptyVisibility_);
    return;
  }
  const auto found = ids_.find(placeholder.contentId_);
  if (found == ids_.end() || found->second == &placeholder) return;
  View& content = *found->second;
  placeholder.content_ = &content;
  childOf(content).widget().inPlaceholder = true;
  content.setVisibility(Visibility::Visible);
  // Unless that has taken it out.
  if (children_.count(&placeholder) > 0) placeholder.setVisibility(Visibility::Visible);
}

void ConstraintLayout::Solver::applyParams(const View& view, const Child& child) {
  const LayoutParams& params = paramsOf(view);
  ConstraintWidget& widget = child.widget();
  widget.visibility = widget.inPlaceholder ? Visibility::Gone : view.getVisibility();

  if (constraint::Guideline* guideline = widget.asGuideline()) {
    if (params.resolvedGuidePercent_ != LayoutParams::kUnset) {
      guideline->setPercent(params.resolvedGuidePercent_);
    } else if (params.resolvedGuideBegin_ != LayoutParams::kUnset) {
      guideline->setBegin(params.resolvedGuideBegin_);
    } else {
      guideline->setEnd(params.resolvedGuideEnd_);
    }
    return;
  }

  if (params.circleConstraint != LayoutParams::kUnset) {
    if (ConstraintWidget* target = targetOf(params.circleConstraint)) {
      widget.connectCircle(*target, params.circleAngle, params.circleRadius);
    }
  } else {
    connectAll(widget, params);
  }

  applySize(widget, kHorizontal, params.width, params.constrainedWidth,
            params.matchConstraintDefaultWidth, params.matchConstraintMinWidth,
            params.matchConstraintMaxWidth, params.matchConstraintPercentWidth, params.leftMargin,
            params.rightMargin);
  applySize(widget, kVertical, params.height, params.constrainedHeight,
            params.matchConstraintDefaultHeight, params.matchConstraintMinHeight,
            params.matchConstraintMaxHeight, params.matchConstraintPercentHeight, params.topMargin,
            params.bottomMargin);
  widget.setDimensionRatio(params.dimensionRatio);
  widget.weight = {params.horizontalWeight, params.verticalWeight};
  widget.chainStyle = {static_cast<constraint::ChainStyle>(params.horizontalChainStyle),
                       static_cast<constraint::ChainStyle>(params.verticalChainStyle)};
  widget.wrapBehaviour = static_cast<constraint::WrapBehaviour>(params.wrapBehaviorInParent);
}

void ConstraintLayout::Solver::connectAll(ConstraintWidget& widget, const LayoutParams& params) {
  if (!connect(widget, Side::Left, params.resolvedLeftToLeft_, Side::Left, params.leftMargin,
               params.resolvedGoneLeftMargin_)) {
    connect(widget, Side::Left, params.resolvedLeftToRight_, Side::Right, params.leftMargin,
            params.resolvedGoneLeftMargin_);
  }
  if (!connect(widget, Side::Right, params.resolvedRightToLeft_, Side::Left, params.rightMargin,
               params.resolvedGoneRightMargin_)) {
    connect(widget, Side::Right, params.resolvedRightToRight_, Side::Right, params.rightMargin,
            params.resolvedGoneRightMargin_);
  }
  if (!connect(widget, Side::Top, params.topToTop, Side::Top, params.topMargin,
               params.goneTopMargin)) {
    connect(widget, Side::Top, params.topToBottom, Side::Bottom, params.topMargin,
            params.goneTopMargin);
  }
  if (!connect(widget, Side::Bottom, params.bottomToTop, Side::Top, params.bottomMargin,
               params.goneBottomMargin)) {
    connect(widget, Side::Bottom, params.bottomToBottom, Side::Bottom, params.bottomMargin,
            params.goneBottomMargin);
  }
  if (!connectBaseline(widget, params, params.baselineToBaseline, Side::Baseline) &&
      !connectBaseline(widget, params, params.baselineToTop, Side::Top)) {
    connectBaseline(widget, params, params.baselineToBottom, Side::Bottom);
  }
  if (params.resolvedHorizontalBias_ >= 0) {
    widget.bias[kHorizontal] = params.resolvedHorizontalBias_;
  }
  if (params.verticalBias >= 0) widget.bias[kVertical] = params.verticalBias;
}

// Whether there is an id, even of nothing.
bool ConstraintLayout::Solver::connect(ConstraintWidget& widget, Side from, int32_t id, Side to,
                                       int32_t margin, int32_t goneMargin) {
  if (id == LayoutParams::kUnset) return false;
  if (ConstraintWidget* target = targetOf(id)) {
    widget.immediateConnect(from, *target, to, margin, goneMargin);
  }
  return true;
}

bool ConstraintLayout::Solver::connectBaseline(ConstraintWidget& widget, const LayoutParams& params,
                                               int32_t id, Side to) {
  if (id == LayoutParams::kUnset) return false;
  ConstraintWidget* target = nullptr;
  if (const auto found = ids_.find(id); found != ids_.end()) {
    target = &childOf(*found->second).widget();
    if (to == Side::Baseline) target->hasBaseline = true;
  } else if (id == layout_.getId() &&
             std::dynamic_pointer_cast<LayoutParams>(layout_.getLayoutParams())) {
    // As in Android, only by its own id and in another ConstraintLayout.
    target = &container_;
  }
  if (!target) return true;
  widget.immediateConnect(Side::Baseline, *target, to, params.baselineMargin,
                          params.goneBaselineMargin);
  widget.hasBaseline = true;
  widget.top.reset();
  widget.bottom.reset();
  return true;
}

ConstraintWidget* ConstraintLayout::Solver::targetOf(int32_t id) {
  const auto found = ids_.find(id);
  if (found != ids_.end()) return &childOf(*found->second).widget();
  return id == LayoutParams::kParentId || id == layout_.getId() ? &container_ : nullptr;
}

void ConstraintLayout::Solver::setOwnSize() {
  const PerOrientation<int32_t> minSize{layout_.minWidth_, layout_.minHeight_};
  const PerOrientation<int32_t> maxSize{layout_.maxWidth_, layout_.maxHeight_};
  container_.position = {};
  for (const size_t orientation : {kHorizontal, kVertical}) {
    const Int available = specs_[orientation].size() - padding_[orientation];
    const Int maximum = maxSize[orientation] - padding_[orientation];
    const MeasureSpec::Mode mode = specs_[orientation].mode();
    Int size;
    if (mode == MeasureSpec::Mode::Exactly) {
      size = min(maximum, available);
    } else if (layout_.getChildCount() == 0) {
      size = max(0, minSize[orientation]);
    } else if (mode == MeasureSpec::Mode::AtMost) {
      size = available;
    }
    container_.maxSize[orientation] = maximum;
    container_.setMinSize(orientation, 0);
    container_.behaviour[orientation] =
        mode == MeasureSpec::Mode::Exactly ? Behaviour::Fixed : Behaviour::WrapContent;
    container_.setSize(orientation, size);
    container_.setMinSize(orientation, minSize[orientation] - padding_[orientation]);
  }
}

Int ConstraintLayout::Solver::getMeasured(size_t orientation) const {
  const Int wanted = container_.getSize(orientation) + padding_[orientation];
  const int32_t resolved = resolveSizeAndState(wanted, specs_[orientation], 0) & kMeasuredSizeMask;
  const int32_t maximum = orientation == kHorizontal ? layout_.maxWidth_ : layout_.maxHeight_;
  return std::min(maximum, resolved) |
         (container_.isMeasuredTooSmall(orientation) ? kMeasuredStateTooSmall : 0);
}

MeasureSpec ConstraintLayout::Solver::specOf(const ConstraintWidget& widget, const Child& child,
                                             const View& view, const Measure& measure,
                                             size_t orientation) const {
  const MeasureSpec own = specs_[orientation];
  const Int padding = padding_[orientation];
  switch (measure.behaviour[orientation]) {
    case Behaviour::Fixed: return MeasureSpec::exactly(measure.size[orientation]);
    case Behaviour::MatchParent: {
      const Int margins = orientation == kHorizontal
                              ? Int(widget.left.margin) + widget.right.margin
                              : Int(widget.top.margin) + widget.bottom.margin;
      return getChildMeasureSpec(own, padding + margins, LayoutParams::kMatchParent);
    }
    case Behaviour::MatchConstraint: {
      if (measure.strategy == Measure::Strategy::SelfDimensions) break;
      const size_t other = 1 - orientation;
      const Int otherMeasured =
          other == kHorizontal ? view.getMeasuredWidth() : view.getMeasuredHeight();
      if (measure.strategy == Measure::Strategy::UseGivenDimensions ||
          widget.matchStyle[orientation] != MatchStyle::Wrap ||
          otherMeasured == widget.getSize(other) || child.placeholder ||
          widget.isResolved(orientation)) {
        return MeasureSpec::exactly(widget.getSize(orientation));
      }
      break;
    }
    case Behaviour::WrapContent: break;
  }
  return getChildMeasureSpec(own, padding, LayoutParams::kWrapContent);
}

void ConstraintLayout::Solver::measure(ConstraintWidget& widget, Measure& measure) {
  // One with no view has left since the solver started.
  if (!widget.view || (widget.visibility == Visibility::Gone && !widget.inPlaceholder)) {
    measure.measuredSize = {};
    measure.measuredBaseline = 0;
    return;
  }
  if (!widget.parent) return;

  View& view = *widget.view;
  const Child& child = childOf(view);
  // The view may leave as it is measured, but is there until that is done.
  ConstraintHelper* const helper = child.helper;
  PerOrientation<MeasureSpec> specs{specOf(widget, child, view, measure, kHorizontal),
                                    specOf(widget, child, view, measure, kVertical)};

  if (view.getMeasuredWidth() == widget.getWidth() &&
      view.getMeasuredWidth() < container_.getWidth() &&
      view.getMeasuredHeight() == widget.getHeight() &&
      view.getMeasuredHeight() < container_.getHeight() &&
      view.getBaseline() == widget.baselineDistance && !widget.isMeasureRequested() &&
      isSimilarSpec(widget.lastWidthSpec, specs[kHorizontal], widget.getWidth()) &&
      isSimilarSpec(widget.lastHeightSpec, specs[kVertical], widget.getHeight())) {
    measure.measuredSize = {widget.getWidth(), widget.getHeight()};
    measure.measuredBaseline = widget.baselineDistance;
    return;
  }

  PerOrientation<Int> size{};
  int32_t baseline = 0;
  const auto fillsConstraints = [&](size_t orientation) {
    return measure.behaviour[orientation] == Behaviour::MatchConstraint &&
           widget.matchStyle[orientation] == MatchStyle::Spread;
  };
  // The solver finds the size of one that fills its constraints both ways.
  if (measure.strategy != Measure::Strategy::SelfDimensions || !fillsConstraints(kHorizontal) ||
      !fillsConstraints(kVertical)) {
    const auto measureView = [&] {
      if (helper) {
        helper->measureWidget(specs[kHorizontal], specs[kVertical]);
      } else {
        view.measure(specs[kHorizontal], specs[kVertical]);
      }
      widget.setLastMeasureSpec(specs[kHorizontal], specs[kVertical]);
      size = {view.getMeasuredWidth(), view.getMeasuredHeight()};
      baseline = view.getBaseline();
    };
    measureView();
    bool limited = false;
    for (const size_t orientation : {kHorizontal, kVertical}) {
      Int limitedSize = size[orientation];
      const int32_t minimum = widget.matchMin[orientation];
      const int32_t maximum = widget.matchMax[orientation];
      if (minimum > 0) limitedSize = max(minimum, limitedSize);
      if (maximum > 0) limitedSize = min(maximum, limitedSize);
      if (limitedSize == size[orientation]) continue;
      specs[orientation] = MeasureSpec::exactly(limitedSize);
      limited = true;
    }
    if (limited) measureView();
  }

  measure.measuredNeedsSolverPass =
      size != measure.size || (baseline != -1 && widget.baselineDistance != baseline);
  measure.measuredSize = size;
  measure.measuredBaseline = baseline;
}

void ConstraintLayout::Solver::didMeasures() {
  forEach([this](View&, Child& child) {
    if (!child.placeholder || !child.placeholder->content_) return;
    ConstraintWidget& widget = child.widget();
    ConstraintWidget& content = childOf(*child.placeholder->content_).widget();
    // Its size is 0 otherwise.
    content.visibility = Visibility::Visible;
    for (const size_t orientation : {kHorizontal, kVertical}) {
      if (widget.behaviour[orientation] == Behaviour::Fixed) continue;
      widget.setSize(orientation, content.getSize(orientation));
    }
    content.visibility = Visibility::Gone;
  });
}

void ConstraintLayout::Solver::layoutChildren() {
  const Running running(*this);
  forEach([](View& view, Child& child) {
    const ConstraintWidget& widget = child.widget();
    if (widget.inPlaceholder) return;
    if (view.getVisibility() == Visibility::Gone && !child.helper &&
        !paramsOf(view).isGuideline()) {
      return;
    }
    const Int left = widget.getX();
    const Int top = widget.getY();
    const Int right = left + widget.getWidth();
    const Int bottom = top + widget.getHeight();
    view.layout(left, top, right, bottom);
    if (!child.placeholder || !child.placeholder->content_) return;
    child.placeholder->content_->setVisibility(Visibility::Visible);
    if (!child.placeholder || !child.placeholder->content_) return;
    child.placeholder->content_->layout(left, top, right, bottom);
  });
  forEach([](View&, Child& child) {
    if (!child.helper || child.helper->widget_) return;
    child.widget().setSize(kHorizontal, 0);
    child.widget().setSize(kVertical, 0);
  });
}

ConstraintLayout::ConstraintLayout() : solver_(std::make_unique<Solver>(*this)) {}

ConstraintLayout::~ConstraintLayout() = default;

ConstraintLayout::LayoutParams& ConstraintLayout::paramsOf(const View& child) {
  return static_cast<LayoutParams&>(*child.getLayoutParams());
}

void ConstraintLayout::setMinWidth(int32_t width) {
  if (std::exchange(minWidth_, width) != width) requestLayout();
}

void ConstraintLayout::setMinHeight(int32_t height) {
  if (std::exchange(minHeight_, height) != height) requestLayout();
}

void ConstraintLayout::setMaxWidth(int32_t width) {
  if (std::exchange(maxWidth_, width) != width) requestLayout();
}

void ConstraintLayout::setMaxHeight(int32_t height) {
  if (std::exchange(maxHeight_, height) != height) requestLayout();
}

View* ConstraintLayout::getViewById(int32_t id) const {
  if (id == kNoId) return nullptr;
  for (int32_t i = getChildCount() - 1; i >= 0; i--) {
    if (getChildAt(i)->getId() == id) return getChildAt(i);
  }
  return nullptr;
}

std::shared_ptr<LayoutParams> ConstraintLayout::generateDefaultLayoutParams() {
  return std::make_shared<LayoutParams>(LayoutParams::kWrapContent, LayoutParams::kWrapContent);
}

std::shared_ptr<LayoutParams> ConstraintLayout::generateLayoutParams(
    const std::shared_ptr<view::LayoutParams>& source) {
  return std::make_shared<LayoutParams>(*source);
}

bool ConstraintLayout::checkLayoutParams(const view::LayoutParams& params) const {
  return dynamic_cast<const LayoutParams*>(&params) != nullptr;
}

void ConstraintLayout::onViewAdded(View& child) { solver_->add(child); }

void ConstraintLayout::onViewRemoved(View& child) { solver_->remove(child); }

void ConstraintLayout::onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  // A child that is being measured has had a platform measure this layout again, as by taking it to
  // another tree. The solver still needs what it has for the first one, so this has to wait.
  if (solver_->isSolving()) {
    measuredMeanwhile_ = true;
    setMeasuredDimension(resolveSizeAndState(0, widthSpec, 0),
                         resolveSizeAndState(0, heightSpec, 0));
    return;
  }
  measuredMeanwhile_ = false;
  try {
    solver_->solve(widthSpec, heightSpec);
  } catch (...) {
    if (std::exchange(measuredMeanwhile_, false)) requestLayout();
    throw;
  }
  setMeasuredDimension(solver_->getMeasured(kHorizontal), solver_->getMeasured(kVertical));
  if (std::exchange(measuredMeanwhile_, false)) requestLayout();
}

void ConstraintLayout::onLayout(bool /*changed*/, Int /*left*/, Int /*top*/, Int /*right*/,
                                Int /*bottom*/) {
  // They get their places once this layout is measured again.
  if (!solver_->isSolving()) solver_->layoutChildren();
}

}  // namespace hydroid::view
