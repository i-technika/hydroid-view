#include <gtest/gtest.h>

#include <cstdint>
#include <limits>

#include "hydroid/view/MeasureSpec.h"

using hydroid::view::getDefaultSize;
using hydroid::view::kMeasuredStateTooSmall;
using hydroid::view::MeasureSpec;
using hydroid::view::resolveSize;
using hydroid::view::resolveSizeAndState;

TEST(MeasureSpec, HasTheBitsOfAndroid) {
  EXPECT_EQ(MeasureSpec::unspecified(5).bits(), 5);
  EXPECT_EQ(MeasureSpec::exactly(5).bits(), 0x40000005);
  EXPECT_EQ(MeasureSpec::atMost(5).bits(), std::numeric_limits<int32_t>::min() + 5);
  EXPECT_EQ(MeasureSpec::atMost(5).mode(), MeasureSpec::Mode::AtMost);
  EXPECT_EQ(MeasureSpec::atMost(5).size(), 5);
}

TEST(MeasureSpec, DropsWhatIsAboveThirtyBits) {
  EXPECT_EQ(MeasureSpec::exactly(-1).size(), 0x3fffffff);
  EXPECT_EQ(MeasureSpec::exactly(-1).mode(), MeasureSpec::Mode::Exactly);
}

TEST(MeasureSpec, AdjustStopsAtZero) {
  EXPECT_EQ(MeasureSpec::exactly(10).adjust(-4), MeasureSpec::exactly(6));
  EXPECT_EQ(MeasureSpec::atMost(10).adjust(-11), MeasureSpec::atMost(0));
  EXPECT_EQ(MeasureSpec::unspecified(10).adjust(-4), MeasureSpec::unspecified(10));
  // The sum wraps around to below 0, as Java's int does.
  EXPECT_EQ(MeasureSpec::exactly(0x3fffffff).adjust(std::numeric_limits<int32_t>::max()),
            MeasureSpec::exactly(0));
}

TEST(MeasureSpec, ToString) {
  EXPECT_EQ(MeasureSpec::unspecified().toString(), "MeasureSpec: UNSPECIFIED 0");
  EXPECT_EQ(MeasureSpec::exactly(10).toString(), "MeasureSpec: EXACTLY 10");
  EXPECT_EQ(MeasureSpec::atMost(10).toString(), "MeasureSpec: AT_MOST 10");
  EXPECT_EQ(MeasureSpec::fromBits(-1).toString(), "MeasureSpec: -1073741824 1073741823");
}

TEST(MeasureSpec, ResolveSize) {
  EXPECT_EQ(resolveSizeAndState(20, MeasureSpec::atMost(10), 0), 10 | kMeasuredStateTooSmall);
  EXPECT_EQ(resolveSizeAndState(10, MeasureSpec::atMost(10), 0), 10);
  EXPECT_EQ(resolveSizeAndState(5, MeasureSpec::atMost(10), 0), 5);
  EXPECT_EQ(resolveSizeAndState(20, MeasureSpec::exactly(10), 0), 10);
  EXPECT_EQ(resolveSizeAndState(20, MeasureSpec::unspecified(10), 0), 20);
  EXPECT_EQ(resolveSizeAndState(5, MeasureSpec::exactly(10), kMeasuredStateTooSmall | 3),
            10 | kMeasuredStateTooSmall);
  EXPECT_EQ(resolveSize(20, MeasureSpec::atMost(10)), 10);
}

TEST(MeasureSpec, DefaultSizeTakesAllThereIs) {
  EXPECT_EQ(getDefaultSize(3, MeasureSpec::atMost(10)), 10);
  EXPECT_EQ(getDefaultSize(3, MeasureSpec::exactly(10)), 10);
  EXPECT_EQ(getDefaultSize(3, MeasureSpec::unspecified(10)), 3);
}
