#pragma once

#include <memory>

namespace hydroid::view {

// A measure() or layout() that is running, with all those it calls. A child may change its params
// or its parent during one, while those that called it still use what it had. Android leaves that
// to the garbage collector, and here keep() has it stay until the outermost one is done.
class LayoutPass {
 public:
  LayoutPass();
  ~LayoutPass();
  LayoutPass(const LayoutPass&) = delete;
  LayoutPass& operator=(const LayoutPass&) = delete;

  static bool isRunning();
  static void keep(std::shared_ptr<const void> object);
};

}  // namespace hydroid::view
