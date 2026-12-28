// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ViewGroup.LayoutParams and MarginLayoutParams of
// AOSP's android17-qpr2-release.

#pragma once

#include <cstdint>
#include <limits>

#include "hydroid/view/LayoutDirection.h"

namespace hydroid::view {

class MarginLayoutParams;

// What a view asks of the group it is in. Each kind of group has a subclass for what it reads.
class LayoutParams {
 public:
  static constexpr int32_t kMatchParent = -1;
  static constexpr int32_t kWrapContent = -2;

  LayoutParams(int32_t w, int32_t h) : width(w), height(h) {}
  virtual ~LayoutParams() = default;

  // The same object where it has margins, or null.
  virtual MarginLayoutParams* asMargin() { return nullptr; }
  virtual const MarginLayoutParams* asMargin() const { return nullptr; }
  virtual void resolveLayoutDirection(LayoutDirection) {}

  int32_t width;
  int32_t height;

 protected:
  LayoutParams(const LayoutParams&) = default;
  LayoutParams& operator=(const LayoutParams&) = default;
};

class MarginLayoutParams : public LayoutParams {
 public:
  MarginLayoutParams(int32_t w, int32_t h) : LayoutParams(w, h) {}
  // The size, and the margins too where `source` has them.
  explicit MarginLayoutParams(const LayoutParams& source);
  MarginLayoutParams(const MarginLayoutParams&) = default;
  MarginLayoutParams& operator=(const MarginLayoutParams&) = default;

  MarginLayoutParams* asMargin() override { return this; }
  const MarginLayoutParams* asMargin() const override { return this; }

  void setMargins(int32_t left, int32_t top, int32_t right, int32_t bottom);
  // A start or end margin takes the place of both the left and the right one.
  void setMarginStart(int32_t start);
  void setMarginEnd(int32_t end);
  int32_t getMarginStart();
  int32_t getMarginEnd();
  bool isMarginRelative() const { return start_ != kUndefined || end_ != kUndefined; }

  LayoutDirection getLayoutDirection() const { return direction_; }
  void resolveLayoutDirection(LayoutDirection direction) override;

  int32_t leftMargin = 0;
  int32_t topMargin = 0;
  int32_t rightMargin = 0;
  int32_t bottomMargin = 0;

 private:
  static constexpr int32_t kUndefined = std::numeric_limits<int32_t>::min();

  void resolveMargins();

  int32_t start_ = kUndefined;
  int32_t end_ = kUndefined;
  LayoutDirection direction_ = LayoutDirection::Ltr;
  bool needsResolution_ = false;
};

}  // namespace hydroid::view
