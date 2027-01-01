#include "hydroid_view.h"

#include "hydroid/view/MeasureSpec.h"

using hydroid::view::MeasureSpec;

const char* hydroid_view_version(void) noexcept { return HYDROID_VIEW_VERSION; }

int32_t hydroid_view_measure_spec_make(int32_t size, hydroid_view_measure_mode mode) noexcept {
  return MeasureSpec(size, static_cast<MeasureSpec::Mode>(static_cast<uint32_t>(mode) << 30))
      .bits();
}

hydroid_view_measure_mode hydroid_view_measure_spec_mode(int32_t spec) noexcept {
  const auto mode = static_cast<uint32_t>(MeasureSpec::fromBits(spec).mode());
  return static_cast<hydroid_view_measure_mode>(mode >> 30);
}

int32_t hydroid_view_measure_spec_size(int32_t spec) noexcept {
  return MeasureSpec::fromBits(spec).size();
}

int32_t hydroid_view_resolve_size_and_state(int32_t size, int32_t spec,
                                            int32_t child_measured_state) noexcept {
  return hydroid::view::resolveSizeAndState(size, MeasureSpec::fromBits(spec),
                                            child_measured_state);
}

int32_t hydroid_view_get_default_size(int32_t size, int32_t spec) noexcept {
  return hydroid::view::getDefaultSize(size, MeasureSpec::fromBits(spec));
}
