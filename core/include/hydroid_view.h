/* C API of the view core of hydroid-view, used by the Swift views. It is not stable before 1.0. */
#ifndef HYDROID_VIEW_H
#define HYDROID_VIEW_H

#include <stdint.h>

#include "hydroid/view/Version.h"

#if defined(__clang__)
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-extension"
#pragma clang assume_nonnull begin
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* Version of the library that was built, "major.minor.patch". The string is static. */
const char* hydroid_view_version(void);

/* ---- Measure specs ----
 *
 * A size in pixels and a mode in one int, with the bits of android.view.View.MeasureSpec. */
typedef enum hydroid_view_measure_mode {
  HYDROID_VIEW_MEASURE_UNSPECIFIED = 0,
  HYDROID_VIEW_MEASURE_EXACTLY = 1,
  HYDROID_VIEW_MEASURE_AT_MOST = 2
} hydroid_view_measure_mode;

int32_t hydroid_view_measure_spec_make(int32_t size, hydroid_view_measure_mode mode);
hydroid_view_measure_mode hydroid_view_measure_spec_mode(int32_t spec);
int32_t hydroid_view_measure_spec_size(int32_t spec);

/* As View.resolveSizeAndState and View.getDefaultSize. */
int32_t hydroid_view_resolve_size_and_state(int32_t size, int32_t spec,
                                            int32_t child_measured_state);
int32_t hydroid_view_get_default_size(int32_t size, int32_t spec);

#ifdef __cplusplus
}
#endif

#if defined(__clang__)
#pragma clang assume_nonnull end
#pragma clang diagnostic pop
#endif

#endif
