// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, requestLayoutDuringLayout() of ViewRootImpl.

#pragma once

#include <vector>

namespace hydroid::view {

class View;

// The layout() of a tree that is running, and the views in it that ask for another one meanwhile.
// One that has its place already would be forgotten, as layout() has all above it as done at its
// end. It asks again then, for the platform to measure and lay out once more.
class LayoutRequests {
 public:
  explicit LayoutRequests(View& root);
  ~LayoutRequests();
  LayoutRequests(const LayoutRequests&) = delete;
  LayoutRequests& operator=(const LayoutRequests&) = delete;

  // The layout is done.
  void finish();

  // Of the tree of the view. Null if none is running.
  static LayoutRequests* of(const View& view);
  // The view is being destroyed.
  static void forget(const View& view);

  // Around a request, which goes on to the parents of the view. Only the first one counts.
  class Request {
   public:
    explicit Request(View& view);
    ~Request();
    Request(const Request&) = delete;
    Request& operator=(const Request&) = delete;

   private:
    LayoutRequests* requests_;
  };

 private:
  bool isWaiting(const View& view) const;

  View& root_;
  LayoutRequests* const outer_;
  bool requesting_ = false;
  bool finished_ = false;
  // Null for one that was destroyed.
  std::vector<View*> views_;
};

}  // namespace hydroid::view
