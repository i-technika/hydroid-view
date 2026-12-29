// Copyright (C) 2019 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, VirtualLayout and Flow of ConstraintLayout 2.2.2.

#pragma once

#include <cstdint>
#include <optional>

#include "hydroid/view/ConstraintHelper.h"
#include "hydroid/view/ConstraintLayout.h"

namespace hydroid::view {

namespace constraint {
class Flow;
}

// As androidx.constraintlayout.helper.widget.Flow: places those it is about one after the other, in
// one line or in as many as they need. Its padding is around them, and they have its visibility
// once that is set.
//
// It measures them itself. So it must not be destroyed while one of them is measured, but may leave
// its layout.
class Flow : public ConstraintHelper {
 public:
  using ChainStyle = ConstraintLayout::ChainStyle;
  enum class Orientation : int32_t { Horizontal = 0, Vertical = 1 };
  // One line, a chain for each line, rows and columns that are aligned, or chains with
  // setMaxElementsWrap() for each line anew.
  enum class WrapMode : int32_t { None = 0, Chain = 1, Aligned = 2, ChainNew = 3 };
  enum class HorizontalAlign : int32_t { Start = 0, End = 1, Center = 2 };
  enum class VerticalAlign : int32_t { Top = 0, Bottom = 1, Center = 2, Baseline = 3 };

  Flow();

  void setVisibility(Visibility visibility) override;

  void setOrientation(Orientation orientation);
  void setWrapMode(WrapMode mode);
  // Of the chains. Those of the first and the last line are the same unless they are set.
  void setHorizontalStyle(ChainStyle style);
  void setVerticalStyle(ChainStyle style);
  void setFirstHorizontalStyle(std::optional<ChainStyle> style);
  void setFirstVerticalStyle(std::optional<ChainStyle> style);
  void setLastHorizontalStyle(std::optional<ChainStyle> style);
  void setLastVerticalStyle(std::optional<ChainStyle> style);
  void setHorizontalBias(float bias);
  void setVerticalBias(float bias);
  // With the style of the same line.
  void setFirstHorizontalBias(float bias);
  void setFirstVerticalBias(float bias);
  void setLastHorizontalBias(float bias);
  void setLastVerticalBias(float bias);
  void setHorizontalAlign(HorizontalAlign align);
  void setVerticalAlign(VerticalAlign align);
  void setHorizontalGap(int32_t gap);
  void setVerticalGap(int32_t gap);
  // In a line. No limit for 0 and less.
  void setMaxElementsWrap(int32_t max);

 protected:
  void updatePreLayout(bool isRtl) override;
  void measureWidget(MeasureSpec widthSpec, MeasureSpec heightSpec) override;

 private:
  constraint::Flow& flow() const;
};

}  // namespace hydroid::view
