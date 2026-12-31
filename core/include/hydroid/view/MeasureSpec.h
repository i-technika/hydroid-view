// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, View of AOSP's android17-qpr2-release.

#pragma once

#include <cstdint>
#include <string>

namespace hydroid::view {

// What a parent asks of a child's width or height: a size in pixels and a mode, in one int with the
// bits of android.view.View.MeasureSpec.
class MeasureSpec {
 public:
  enum class Mode : uint32_t {
    Unspecified = 0u << 30,  // As large as it likes
    Exactly = 1u << 30,      // This size
    AtMost = 2u << 30,       // Up to this size
  };

  constexpr MeasureSpec() = default;
  // A size has 30 bits, and as in Android the bits above those are dropped.
  constexpr MeasureSpec(int32_t size, Mode mode)
      : bits_((static_cast<uint32_t>(size) & ~kModeMask) | static_cast<uint32_t>(mode)) {}

  static constexpr MeasureSpec fromBits(int32_t bits) {
    MeasureSpec spec;
    spec.bits_ = static_cast<uint32_t>(bits);
    return spec;
  }
  static constexpr MeasureSpec exactly(int32_t size) { return {size, Mode::Exactly}; }
  static constexpr MeasureSpec atMost(int32_t size) { return {size, Mode::AtMost}; }
  static constexpr MeasureSpec unspecified(int32_t size = 0) { return {size, Mode::Unspecified}; }

  constexpr Mode mode() const { return static_cast<Mode>(bits_ & kModeMask); }
  constexpr int32_t size() const { return static_cast<int32_t>(bits_ & ~kModeMask); }
  // The int Android has for it.
  constexpr int32_t bits() const { return static_cast<int32_t>(bits_); }

  // As MeasureSpec.adjust: `delta` more, but not below 0. An unspecified one stays as it is.
  MeasureSpec adjust(int32_t delta) const;
  // As MeasureSpec.toString: "MeasureSpec: EXACTLY 10".
  std::string toString() const;

  constexpr bool operator==(MeasureSpec other) const { return bits_ == other.bits_; }
  constexpr bool operator!=(MeasureSpec other) const { return bits_ != other.bits_; }

 private:
  static constexpr uint32_t kModeMask = 3u << 30;

  uint32_t bits_ = 0;
};

// The bits of a measured size, as View.MEASURED_SIZE_MASK and its neighbours.
inline constexpr int32_t kMeasuredSizeMask = 0x00ffffff;
inline constexpr int32_t kMeasuredStateMask = static_cast<int32_t>(0xff000000u);
inline constexpr int32_t kMeasuredStateTooSmall = 0x01000000;

// As View.resolveSizeAndState: the size a view that wants `size` gets, with
// kMeasuredStateTooSmall where that is less than it wants.
int32_t resolveSizeAndState(int32_t size, MeasureSpec spec, int32_t childMeasuredState);
// As View.resolveSize: the same with no state.
int32_t resolveSize(int32_t size, MeasureSpec spec);
// As View.getDefaultSize: all it may have, and `size` where nothing limits it.
int32_t getDefaultSize(int32_t size, MeasureSpec spec);

}  // namespace hydroid::view
