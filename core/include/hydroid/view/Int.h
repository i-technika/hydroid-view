#pragma once

#include <cstdint>
#include <limits>

namespace hydroid::view {

// Java's int. Sums, differences and products that do not fit wrap around, where those of C++ would
// be undefined, so that the layouts ported from Android give its answers for any input.
class Int {
 public:
  constexpr Int() = default;
  constexpr Int(int32_t value) : value_(value) {}
  constexpr operator int32_t() const { return value_; }

  // Java's cast of a float: towards 0, what does not fit to the nearest int, and NaN to 0.
  static constexpr Int fromFloat(float value) {
    if (value != value) return 0;
    if (value >= 2147483648.0f) return std::numeric_limits<int32_t>::max();
    if (value <= -2147483648.0f) return std::numeric_limits<int32_t>::min();
    return static_cast<int32_t>(value);
  }

  constexpr Int operator-() const { return wrap(0u - bits()); }
  constexpr Int& operator+=(Int other) { return *this = wrap(bits() + other.bits()); }
  constexpr Int& operator-=(Int other) { return *this = wrap(bits() - other.bits()); }

  // An int32_t on either side has its own overload, as the built-in operators would fit as well.
  friend constexpr Int operator+(Int a, Int b) { return a += b; }
  friend constexpr Int operator+(Int a, int32_t b) { return a += b; }
  friend constexpr Int operator+(int32_t a, Int b) { return Int(a) += b; }
  friend constexpr Int operator-(Int a, Int b) { return a -= b; }
  friend constexpr Int operator-(Int a, int32_t b) { return a -= b; }
  friend constexpr Int operator-(int32_t a, Int b) { return Int(a) -= b; }
  friend constexpr Int operator*(Int a, Int b) { return wrap(a.bits() * b.bits()); }
  friend constexpr Int operator*(Int a, int32_t b) { return a * Int(b); }
  friend constexpr Int operator*(int32_t a, Int b) { return Int(a) * b; }
  friend constexpr Int operator<<(Int a, int32_t shift) { return wrap(a.bits() << shift); }

 private:
  static constexpr Int wrap(uint32_t bits) { return static_cast<int32_t>(bits); }
  constexpr uint32_t bits() const { return static_cast<uint32_t>(value_); }

  int32_t value_ = 0;
};

constexpr Int max(Int a, Int b) { return a < b ? b : a; }
constexpr Int min(Int a, Int b) { return b < a ? b : a; }

}  // namespace hydroid::view
