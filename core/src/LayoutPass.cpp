#include "LayoutPass.h"

#include <utility>
#include <vector>

namespace hydroid::view {

namespace {

// All use of views is on the UI thread, but a test may have another one of its own.
thread_local int depth = 0;
thread_local std::vector<std::shared_ptr<const void>> kept;

}  // namespace

LayoutPass::LayoutPass() { ++depth; }

LayoutPass::~LayoutPass() {
  if (--depth > 0) return;
  // A view that goes with these takes its children out, which comes back to keep().
  const auto done = std::exchange(kept, {});
}

bool LayoutPass::isRunning() { return depth > 0; }

void LayoutPass::keep(std::shared_ptr<const void> object) {
  if (isRunning() && object) kept.push_back(std::move(object));
}

}  // namespace hydroid::view
