#include <gtest/gtest.h>

#include "hydroid/view/MeasureSpec.h"
#include "hydroid_view.h"

using hydroid::view::MeasureSpec;

TEST(CApi, HasTheVersionOfTheProject) {
  EXPECT_STREQ(hydroid_view_version(), HYDROID_VIEW_PROJECT_VERSION);
}

TEST(CApi, HasTheSpecsOfTheCore) {
  const int32_t spec = hydroid_view_measure_spec_make(7, HYDROID_VIEW_MEASURE_AT_MOST);
  EXPECT_EQ(spec, MeasureSpec::atMost(7).bits());
  EXPECT_EQ(hydroid_view_measure_spec_mode(spec), HYDROID_VIEW_MEASURE_AT_MOST);
  EXPECT_EQ(hydroid_view_measure_spec_size(spec), 7);
  EXPECT_EQ(hydroid_view_resolve_size_and_state(9, spec, 0),
            7 | hydroid::view::kMeasuredStateTooSmall);
  EXPECT_EQ(hydroid_view_resolve_size_and_state(5, spec, hydroid::view::kMeasuredStateTooSmall),
            5 | hydroid::view::kMeasuredStateTooSmall);
  EXPECT_EQ(hydroid_view_get_default_size(3, spec), 7);
}
