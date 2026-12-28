#pragma once

#include <array>
#include <memory>
#include <utility>

#include "hydroid/view/View.h"

namespace hydroid::view {

// A view that wants a size, as one with a text or an image does.
class TestView : public View {
 public:
  TestView(int32_t width, int32_t height, int32_t baseline = -1)
      : wantedWidth(width), wantedHeight(height), baseline_(baseline) {}

  int32_t getBaseline() override { return baseline_; }

  int32_t wantedWidth;
  int32_t wantedHeight;
  int measureCount = 0;
  int rootRequests = 0;

 protected:
  void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec) override {
    ++measureCount;
    setMeasuredDimension(resolveSizeAndState(wantedWidth, widthSpec, 0),
                         resolveSizeAndState(wantedHeight, heightSpec, 0));
  }
  void onRootLayoutRequested() override { ++rootRequests; }

 private:
  int32_t baseline_;
};

// Left, top, right and bottom.
using Frame = std::array<int32_t, 4>;

inline Frame frameOf(const View& view) {
  return {view.getLeft(), view.getTop(), view.getRight(), view.getBottom()};
}

inline void measureAndLayout(View& root, MeasureSpec width, MeasureSpec height) {
  root.measure(width, height);
  root.layout(0, 0, root.getMeasuredWidth(), root.getMeasuredHeight());
}

inline void measureAndLayout(View& root, int32_t width, int32_t height) {
  measureAndLayout(root, MeasureSpec::exactly(width), MeasureSpec::exactly(height));
}

}  // namespace hydroid::view
