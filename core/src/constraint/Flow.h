// Copyright (C) 2019 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Flow of ConstraintLayout 2.2.2.

#pragma once

#include <memory>
#include <optional>
#include <vector>

#include "VirtualLayout.h"

namespace hydroid::view::constraint {

// What an app can set on a Flow.
struct FlowSettings {
  enum class WrapMode {
    // All in one line.
    None,
    // Each line is a chain.
    Chain,
    // In rows and columns that are aligned.
    Aligned,
    // As Chain, but a line that is full counts anew for maxElements.
    ChainNew,
  };
  // Of a widget in its line. The start and the end of the vertical one are the top and the bottom,
  // and only that has a baseline.
  enum class Align { Start, End, Center, Baseline };

  // The one the lines go in.
  size_t orientation = kHorizontal;
  WrapMode wrapMode = WrapMode::None;
  PerOrientation<ChainStyle> style{};
  PerOrientation<float> lineBias{0.5f, 0.5f};
  // Of the first and of the last line, where those have another one.
  PerOrientation<std::optional<ChainStyle>> firstStyle{};
  PerOrientation<float> firstBias{0.5f, 0.5f};
  PerOrientation<std::optional<ChainStyle>> lastStyle{};
  PerOrientation<float> lastBias{0.5f, 0.5f};
  PerOrientation<Align> align{Align::Center, Align::Center};
  PerOrientation<int32_t> gap{};
  // In a line. No limit for 0 and less.
  int32_t maxElements = -1;
};

// Puts its widgets one after the other, in one line or in as many as they need.
class Flow : public VirtualLayout, public FlowSettings {
 public:
  void updateConstraints() override;
  void restoreConnections() override;
  void measure(MeasureSpec widthSpec, MeasureSpec heightSpec) override;
  void addToSolver(LinearSystem& system) override;

  std::unique_ptr<HelperWidget> makeSame() const override {
    auto same = std::make_unique<Flow>();
    static_cast<FlowSettings&>(*same) = *this;
    return same;
  }

 private:
  struct Line {
    // Of the flow as it was measured.
    size_t orientation = kHorizontal;
    // The ones the line is between, by orientation, and the padding to those.
    PerOrientation<ConstraintAnchor*> from{};
    PerOrientation<ConstraintAnchor*> to{};
    PerOrientation<Int> fromPadding{};
    PerOrientation<Int> toPadding{};
    // Of shown_.
    size_t start = 0;
    size_t count = 0;
    int32_t matchCount = 0;
    // The largest one across the line, which the others are aligned to.
    ConstraintWidget* biggest = nullptr;
    Int biggestSize;
    // With a gap after every widget.
    PerOrientation<Int> size{};
  };

  Int sizeOf(ConstraintWidget& widget, size_t sizeOrientation, Int max);
  void measureLines(Int max, PerOrientation<Int>& measured);
  void addToLine(Line& line, ConstraintWidget& widget, Int max);
  void include(Line& line, ConstraintWidget& widget, const PerOrientation<Int>& widgetSize) const;
  Int lineSize(const Line& line, size_t sizeOrientation) const;
  void measureMatchConstraints(Line& line, Int max);
  void measureAligned(Int max, PerOrientation<Int>& measured);
  size_t alignedIndex(size_t column, size_t row) const;

  void connectLine(const Line& line, size_t index, bool isLast, bool isRtl);
  void connectAcross(const Line& line, size_t index, bool isLast, bool mirrored);
  void alignInLine(const Line& line, ConstraintWidget& widget, ConstraintWidget& baselineWidget,
                   bool isOnlyLine, bool mirrored);
  void connectAligned(bool isRtl);

  // What `left` was connected to before the last one of vertical lines for right to left took it.
  // Until the constraints are made again, and so not after a target of it has left.
  struct Connection {
    ConstraintAnchor* target;
    int32_t margin;
    int32_t goneMargin;
  };
  std::optional<Connection> ownLeft_;
  // Those that are not gone, and whether there were others.
  std::vector<ConstraintWidget*> shown_;
  bool hadGone_ = false;
  std::vector<Line> lines_;
  std::vector<ConstraintWidget*> biggestOfColumns_;
  std::vector<ConstraintWidget*> biggestOfRows_;
  // Whether there were any of these two, ever.
  bool wasAligned_ = false;
  bool measuring_ = false;
};

}  // namespace hydroid::view::constraint
