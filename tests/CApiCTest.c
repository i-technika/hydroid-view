#include "hydroid_view.h"

int main(void) {
  int32_t spec = hydroid_view_measure_spec_make(10, HYDROID_VIEW_MEASURE_AT_MOST);
  return hydroid_view_measure_spec_size(spec) == 10 ? 0 : 1;
}
