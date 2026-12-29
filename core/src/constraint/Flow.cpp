// Copyright (C) 2019 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Flow of ConstraintLayout 2.2.2.

#include "Flow.h"

#include <algorithm>
#include <cmath>

#include "ConstraintWidgetContainer.h"
#include "FloatMath.h"

namespace hydroid::view::constraint {
namespace {

Int limitSize(Int size, MeasureSpec spec) {
  switch (spec.mode()) {
    case MeasureSpec::Mode::Exactly: return spec.size();
    case MeasureSpec::Mode::AtMost: return min(size, spec.size());
    case MeasureSpec::Mode::Unspecified: break;
  }
  return size;
}

// Of a guideline as well, which has the same one for its begin() and end().
ConstraintAnchor& beginOf(ConstraintWidget& widget, size_t orientation) {
  return orientation == kHorizontal ? widget.left : widget.top;
}

ConstraintAnchor& endOf(ConstraintWidget& widget, size_t orientation) {
  return orientation == kHorizontal ? widget.right : widget.bottom;
}

}  // namespace

void Flow::updateConstraints() {
  VirtualLayout::updateConstraints();
  ownLeft_.reset();
  // The solver may run before the next measure(), with the lines of the last one. Android has them
  // even once the flow is not about one of the widgets any more, but here that may be gone for
  // good.
  const auto isThere = [this](const ConstraintWidget* widget) {
    return !widget || std::find(widgets.begin(), widgets.end(), widget) != widgets.end();
  };
  const auto areThere = [&isThere](const std::vector<ConstraintWidget*>& of) {
    return std::all_of(of.begin(), of.end(), isThere);
  };
  // The biggest ones may not be in shown_, where the order was changed below since.
  const bool areAllThere = shown_.size() <= widgets.size() && areThere(shown_) &&
                           areThere(biggestOfColumns_) && areThere(biggestOfRows_) &&
                           std::all_of(lines_.begin(), lines_.end(), [&isThere](const Line& line) {
                             return isThere(line.biggest);
                           });
  if (areAllThere) {
    // As in Android, where these are those in `widgets` themselves then.
    if (!hadGone_) std::copy_n(widgets.begin(), shown_.size(), shown_.begin());
    return;
  }
  shown_.clear();
  lines_.clear();
  biggestOfColumns_.clear();
  biggestOfRows_.clear();
}

// Android goes on from where the last solve has left it, with no margin. It still finds the flow
// through the old target though, which does not lose it there.
void Flow::restoreConnections() {
  if (!ownLeft_) return;
  if (ownLeft_->target) {
    left.connect(ownLeft_->target, ownLeft_->margin, ownLeft_->goneMargin);
  } else {
    left.disconnect();
    left.margin = ownLeft_->margin;
    left.goneMargin = ownLeft_->goneMargin;
  }
  ownLeft_.reset();
}

Int Flow::sizeOf(ConstraintWidget& widget, size_t sizeOrientation, Int max) {
  const size_t opposite = 1 - sizeOrientation;
  if (widget.behaviour[sizeOrientation] != Behaviour::MatchConstraint) {
    return widget.getSize(sizeOrientation);
  }
  switch (widget.matchStyle[sizeOrientation]) {
    case MatchStyle::Spread: return 0;
    case MatchStyle::Percent: {
      const Int value = Int::fromFloat(widget.matchPercent[sizeOrientation] * toFloat(max));
      if (value != widget.getSize(sizeOrientation)) {
        PerOrientation<Behaviour> behaviours = widget.behaviour;
        PerOrientation<Int> sizes{widget.getWidth(), widget.getHeight()};
        behaviours[sizeOrientation] = Behaviour::Fixed;
        sizes[sizeOrientation] = value;
        widget.measureRequested = true;
        measureWidget(widget, behaviours[kHorizontal], sizes[kHorizontal], behaviours[kVertical],
                      sizes[kVertical]);
      }
      return value;
    }
    case MatchStyle::Ratio:
      // The width over the height for both, as on Android.
      return Int::fromFloat(toFloat(widget.getSize(opposite)) * widget.dimensionRatio + 0.5f);
    case MatchStyle::Wrap:
    case MatchStyle::RatioResolved: break;
  }
  return widget.getSize(sizeOrientation);
}

void Flow::measure(MeasureSpec widthSpec, MeasureSpec heightSpec) {
  measuredSize_ = {};
  needsSolverPass_ = false;
  // Two of them may have each other. The one that is asked again is empty then, where Android has
  // its stack overflow.
  if (measuring_) return;
  struct Measuring {
    explicit Measuring(bool& now) : flag(now) { flag = true; }
    ~Measuring() { flag = false; }
    bool& flag;
  };
  const Measuring measuring(measuring_);
  if (!widgets.empty() && !measureChildren()) return;

  shown_.clear();
  lines_.clear();
  biggestOfColumns_.clear();
  biggestOfRows_.clear();
  for (ConstraintWidget* widget : widgets) {
    if (widget->visibility != Visibility::Gone) shown_.push_back(widget);
  }
  hadGone_ = shown_.size() < widgets.size();
  const PerOrientation<Int> padding{paddingLeft_ + paddingRight_, paddingTop_ + paddingBottom_};
  const PerOrientation<MeasureSpec> specs{widthSpec, heightSpec};
  const Int max = specs[orientation].size() - padding[orientation];
  PerOrientation<Int> measured{};
  if (!shown_.empty()) {
    if (wrapMode == WrapMode::Aligned) {
      measureAligned(max, measured);
    } else {
      measureLines(max, measured);
    }
  }
  for (const size_t each : {kHorizontal, kVertical}) {
    measuredSize_[each] = limitSize(measured[each] + padding[each], specs[each]);
    setSize(each, measuredSize_[each]);
  }
  needsSolverPass_ = !widgets.empty();
}

void Flow::measureLines(Int max, PerOrientation<Int>& measured) {
  const size_t across = 1 - orientation;
  Int length;
  int32_t matchCount = 0;
  int32_t countInLine = 0;
  for (size_t i = 0; i < shown_.size(); i++) {
    ConstraintWidget& widget = *shown_[i];
    bool startsLine = i == 0;
    if (wrapMode != WrapMode::None) {
      const Int widgetSize = sizeOf(widget, orientation, max);
      if (widget.behaviour[orientation] == Behaviour::MatchConstraint) matchCount++;
      if (i > 0) {
        startsLine = length == max || length + gap[orientation] + widgetSize > max;
        if (maxElements > 0) {
          startsLine |= wrapMode == WrapMode::ChainNew ? countInLine >= maxElements
                                                       : i % static_cast<size_t>(maxElements) == 0;
        }
      }
      length = startsLine ? widgetSize : length + gap[orientation] + widgetSize;
    }
    if (startsLine) {
      lines_.emplace_back();
      lines_.back().orientation = orientation;
      lines_.back().start = i;
      countInLine = 0;
    }
    countInLine++;
    addToLine(lines_.back(), widget, max);
  }

  const bool wraps = behaviour[kHorizontal] == Behaviour::WrapContent ||
                     behaviour[kVertical] == Behaviour::WrapContent;
  if (matchCount > 0 && wraps) {
    for (Line& line : lines_) measureMatchConstraints(line, max);
  }

  for (size_t i = 0; i < lines_.size(); i++) {
    Line& line = lines_[i];
    line.from = {&left, &top};
    line.to = {&right, &bottom};
    line.fromPadding = {paddingLeft_, paddingTop_};
    line.toPadding = {paddingRight_, paddingBottom_};
    if (i > 0) {
      line.from[across] = &endOf(*lines_[i - 1].biggest, across);
      line.fromPadding[across] = 0;
      measured[across] += gap[across];
    }
    if (i < lines_.size() - 1) {
      line.to[across] = &beginOf(*lines_[i + 1].biggest, across);
      line.toPadding[across] = 0;
    }
    measured[orientation] = hydroid::view::max(measured[orientation], lineSize(line, orientation));
    measured[across] += lineSize(line, across);
  }
}

void Flow::addToLine(Line& line, ConstraintWidget& widget, Int max) {
  PerOrientation<Int> widgetSize{};
  for (const size_t each : {kHorizontal, kVertical}) widgetSize[each] = sizeOf(widget, each, max);
  if (widget.behaviour[orientation] == Behaviour::MatchConstraint) {
    line.matchCount++;
    widgetSize[orientation] = 0;
  }
  include(line, widget, widgetSize);
  line.count++;
}

void Flow::include(Line& line, ConstraintWidget& widget,
                   const PerOrientation<Int>& widgetSize) const {
  const size_t across = 1 - orientation;
  line.size[orientation] += widgetSize[orientation] + gap[orientation];
  if (!line.biggest || line.biggestSize < widgetSize[across]) {
    line.biggest = &widget;
    line.biggestSize = widgetSize[across];
    line.size[across] = widgetSize[across];
  }
}

Int Flow::lineSize(const Line& line, size_t sizeOrientation) const {
  const Int full = line.size[sizeOrientation];
  return sizeOrientation == orientation ? full - gap[orientation] : full;
}

// Shares what is left of the line among those that take it.
void Flow::measureMatchConstraints(Line& line, Int max) {
  if (line.matchCount == 0) return;
  const Int share = (max - lineSize(line, orientation)) / line.matchCount;
  for (size_t i = line.start; i < line.start + line.count; i++) {
    ConstraintWidget& widget = *shown_[i];
    if (widget.behaviour[orientation] != Behaviour::MatchConstraint ||
        widget.matchStyle[orientation] != MatchStyle::Spread) {
      continue;
    }
    PerOrientation<Behaviour> behaviours = widget.behaviour;
    PerOrientation<Int> sizes{widget.getWidth(), widget.getHeight()};
    behaviours[orientation] = Behaviour::Fixed;
    sizes[orientation] = share;
    measureWidget(widget, behaviours[kHorizontal], sizes[kHorizontal], behaviours[kVertical],
                  sizes[kVertical]);
  }

  line.size = {};
  line.biggest = nullptr;
  line.biggestSize = 0;
  for (size_t i = line.start; i < line.start + line.count; i++) {
    ConstraintWidget& widget = *shown_[i];
    PerOrientation<Int> widgetSize{};
    // Android leaves the share out of the height of a vertical line.
    widgetSize[kHorizontal] =
        orientation == kHorizontal ? widget.getWidth() : sizeOf(widget, kHorizontal, max);
    widgetSize[kVertical] = sizeOf(widget, kVertical, max);
    include(line, widget, widgetSize);
  }
}

size_t Flow::alignedIndex(size_t column, size_t row) const {
  return orientation == kVertical ? column * biggestOfRows_.size() + row
                                  : row * biggestOfColumns_.size() + column;
}

void Flow::measureAligned(Int max, PerOrientation<Int>& measured) {
  // Any number that is larger than theirs does the same.
  size_t perLine =
      maxElements > 0 ? std::min(static_cast<size_t>(maxElements), shown_.size() + 1) : 0;
  if (maxElements <= 0) {
    Int length;
    for (ConstraintWidget* widget : shown_) {
      if (widget != shown_.front()) length += gap[orientation];
      length += sizeOf(*widget, orientation, max);
      if (length > max) break;
      perLine++;
    }
  }
  // One less in each line until they fit.
  for (; perLine > 0; perLine--) {
    const auto lineCount = static_cast<size_t>(
        std::ceil(static_cast<float>(shown_.size()) / static_cast<float>(perLine)));
    wasAligned_ = true;
    biggestOfColumns_.assign(orientation == kHorizontal ? perLine : lineCount, nullptr);
    biggestOfRows_.assign(orientation == kHorizontal ? lineCount : perLine, nullptr);
    for (size_t column = 0; column < biggestOfColumns_.size(); column++) {
      for (size_t row = 0; row < biggestOfRows_.size(); row++) {
        const size_t index = alignedIndex(column, row);
        if (index >= shown_.size()) continue;
        ConstraintWidget* const widget = shown_[index];
        ConstraintWidget*& widest = biggestOfColumns_[column];
        const Int width = sizeOf(*widget, kHorizontal, max);
        if (!widest || widest->getWidth() < width) widest = widget;
        ConstraintWidget*& highest = biggestOfRows_[row];
        const Int height = sizeOf(*widget, kVertical, max);
        if (!highest || highest->getHeight() < height) highest = widget;
      }
    }
    measured = {};
    for (const size_t each : {kHorizontal, kVertical}) {
      const std::vector<ConstraintWidget*>& biggest =
          each == kHorizontal ? biggestOfColumns_ : biggestOfRows_;
      for (size_t i = 0; i < biggest.size(); i++) {
        if (!biggest[i]) continue;
        if (i > 0) measured[each] += gap[each];
        measured[each] += sizeOf(*biggest[i], each, max);
      }
    }
    if (measured[orientation] <= max || perLine == 1) break;
  }
}

void Flow::addToSolver(LinearSystem& system) {
  VirtualLayout::addToSolver(system);
  const bool isRtl = parent && parent->isRtl;
  if (wrapMode == WrapMode::Aligned) {
    connectAligned(isRtl);
  } else {
    // There may be more from before the mode was changed.
    const size_t count =
        wrapMode == WrapMode::None ? std::min<size_t>(lines_.size(), 1) : lines_.size();
    for (size_t i = 0; i < count; i++) connectLine(lines_[i], i, i == count - 1, isRtl);
  }
  needsSolverPass_ = false;
}

void Flow::connectLine(const Line& line, size_t index, bool isLast, bool isRtl) {
  for (size_t i = 0; i < line.count; i++) shown_[line.start + i]->resetAnchors();
  const size_t along = line.orientation;
  const size_t across = 1 - along;
  // The widgets of a horizontal line are the other way round, and vertical lines are.
  const bool reversed = isRtl && along == kHorizontal;
  const bool mirrored = isRtl && along == kVertical;
  connectAcross(line, index, isLast, mirrored);

  const auto widgetAt = [&](size_t i) -> ConstraintWidget& {
    return *shown_[line.start + (reversed ? line.count - 1 - i : i)];
  };
  ConstraintWidget* baselineWidget = line.biggest;
  if (across == kVertical && align[across] == Align::Baseline && !baselineWidget->hasBaseline) {
    for (size_t i = 0; i < line.count; i++) {
      if (!widgetAt(i).hasBaseline) continue;
      baselineWidget = &widgetAt(i);
      break;
    }
  }

  // Some may be gone since they were measured. In a vertical line for right to left Android counts
  // these from the wrong end.
  std::optional<size_t> firstVisible;
  std::optional<size_t> lastVisible;
  for (size_t i = 0; i < line.count; i++) {
    const size_t at = line.start + (isRtl ? line.count - 1 - i : i);
    if (shown_[at]->visibility != Visibility::Visible) continue;
    if (!firstVisible) firstVisible = i;
    lastVisible = i;
  }

  ConstraintWidget* previous = nullptr;
  for (size_t i = 0; i < line.count; i++) {
    ConstraintWidget& widget = widgetAt(i);
    if (i == 0) {
      widget.connect(beginOf(widget, along), *line.from[along], line.fromPadding[along]);
    }
    if (&widget == shown_[line.start]) {
      ChainStyle chain = style[along];
      float chainBias = lineBias[along];
      if (line.start == 0 && firstStyle[along]) {
        chain = *firstStyle[along];
        chainBias = firstBias[along];
      } else if (isLast && lastStyle[along]) {
        chain = *lastStyle[along];
        chainBias = lastBias[along];
      }
      widget.chainStyle[along] = chain;
      widget.bias[along] = reversed ? 1 - chainBias : chainBias;
    }
    if (i == line.count - 1) {
      widget.connect(endOf(widget, along), *line.to[along], line.toPadding[along]);
    }
    if (previous) {
      ConstraintAnchor& begin = beginOf(widget, along);
      ConstraintAnchor& end = endOf(*previous, along);
      begin.connect(&end, gap[along]);
      if (firstVisible == i) begin.goneMargin = line.fromPadding[along];
      end.connect(&begin, 0);
      if (lastVisible && *lastVisible + 1 == i) end.goneMargin = line.toPadding[along];
    }
    if (&widget != line.biggest) {
      alignInLine(line, widget, *baselineWidget, isLast && index == 0, mirrored);
    }
    previous = &widget;
  }
}

// The biggest ones of the lines are a chain.
void Flow::connectAcross(const Line& line, size_t index, bool isLast, bool mirrored) {
  const size_t across = 1 - line.orientation;
  ConstraintWidget& biggest = *line.biggest;
  biggest.chainStyle[across] = style[across];
  Int padding = line.fromPadding[across];
  if (index > 0) padding += gap[across];
  ConstraintAnchor& nearSide = mirrored ? endOf(biggest, across) : beginOf(biggest, across);
  ConstraintAnchor& farSide = mirrored ? beginOf(biggest, across) : endOf(biggest, across);
  ConstraintAnchor* const nearTarget = mirrored ? line.to[across] : line.from[across];
  ConstraintAnchor* const farTarget = mirrored ? line.from[across] : line.to[across];
  nearSide.connect(nearTarget, padding);
  if (isLast) farSide.connect(farTarget, line.toPadding[across]);
  if (index > 0) {
    // For the last one of mirrored lines that is the flow itself.
    ConstraintWidget& before = nearTarget->owner;
    if (&before == this && !ownLeft_) {
      ownLeft_ = Connection{left.getTarget(), left.margin, left.goneMargin};
    }
    (mirrored ? beginOf(before, across) : endOf(before, across)).connect(&nearSide, 0);
  }
}

void Flow::alignInLine(const Line& line, ConstraintWidget& widget, ConstraintWidget& baselineWidget,
                       bool isOnlyLine, bool mirrored) {
  const size_t across = 1 - line.orientation;
  if (across == kVertical && align[across] == Align::Baseline && baselineWidget.hasBaseline &&
      &widget != &baselineWidget && widget.hasBaseline) {
    widget.baseline.connect(&baselineWidget.baseline, 0);
    return;
  }
  ConstraintAnchor& from = beginOf(widget, across);
  ConstraintAnchor& to = endOf(widget, across);
  switch (align[across]) {
    case Align::Start:
    case Align::End:
      if ((align[across] == Align::Start) != mirrored) {
        from.connect(&beginOf(*line.biggest, across), 0);
      } else {
        to.connect(&endOf(*line.biggest, across), 0);
      }
      return;
    case Align::Center:
    case Align::Baseline: break;
  }
  if (isOnlyLine && !mirrored) {
    from.connect(line.from[across], line.fromPadding[across]);
    to.connect(line.to[across], line.toPadding[across]);
  } else {
    from.connect(&beginOf(*line.biggest, across), 0);
    to.connect(&endOf(*line.biggest, across), 0);
  }
}

void Flow::connectAligned(bool isRtl) {
  // With no widget that fits in a line there are no columns and no rows. As in Android the widgets
  // stay as they are connected then, but not after a measure() that had some.
  if (!wasAligned_) return;
  for (ConstraintWidget* widget : shown_) widget->resetAnchors();

  // The biggest ones of the columns are a chain, and those of the rows.
  const PerOrientation<ConstraintAnchor*> from{&left, &top};
  const PerOrientation<ConstraintAnchor*> to{&right, &bottom};
  const PerOrientation<Int> fromPadding{paddingLeft_, paddingTop_};
  const PerOrientation<Int> toPadding{paddingRight_, paddingBottom_};
  // Android goes on with the last one of the columns where there is none in the first row.
  ConstraintWidget* previous = nullptr;
  for (const size_t each : {kHorizontal, kVertical}) {
    const bool reversed = isRtl && each == kHorizontal;
    const std::vector<ConstraintWidget*>& biggest =
        each == kHorizontal ? biggestOfColumns_ : biggestOfRows_;
    for (size_t i = 0; i < biggest.size(); i++) {
      ConstraintWidget* const widget = biggest[reversed ? biggest.size() - 1 - i : i];
      if (!widget || widget->visibility == Visibility::Gone) continue;
      if (i == 0) {
        widget->connect(beginOf(*widget, each), *from[each], fromPadding[each]);
        widget->chainStyle[each] = style[each];
        widget->bias[each] = reversed ? 1 - lineBias[each] : lineBias[each];
      }
      if (i == biggest.size() - 1) {
        widget->connect(endOf(*widget, each), *to[each], toPadding[each]);
      }
      if (i > 0 && previous) {
        widget->connect(beginOf(*widget, each), endOf(*previous, each), gap[each]);
        previous->connect(endOf(*previous, each), beginOf(*widget, each), 0);
      }
      previous = widget;
    }
  }

  for (size_t column = 0; column < biggestOfColumns_.size(); column++) {
    for (size_t row = 0; row < biggestOfRows_.size(); row++) {
      const size_t index = alignedIndex(column, row);
      if (index >= shown_.size()) continue;
      ConstraintWidget& widget = *shown_[index];
      if (widget.visibility == Visibility::Gone) continue;
      for (const size_t each : {kHorizontal, kVertical}) {
        ConstraintWidget& biggest =
            each == kHorizontal ? *biggestOfColumns_[column] : *biggestOfRows_[row];
        if (&widget == &biggest) continue;
        widget.connect(beginOf(widget, each), beginOf(biggest, each), 0);
        widget.connect(endOf(widget, each), endOf(biggest, each), 0);
      }
    }
  }
}

}  // namespace hydroid::view::constraint
