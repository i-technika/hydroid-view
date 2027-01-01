// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, requestLayoutDuringLayout() of ViewRootImpl.

#pragma once

#include <cstdint>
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
  // It threw. Those that asked have their requests, but the platform does not hear of them.
  void fail();

  // The one that lays out the view, or something that it is in. Null if none is running.
  static LayoutRequests* of(const View& view);
  // What tells that one from all others. 0 for none.
  static uint64_t idOf(const View& view);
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

  // Around the layout of a view in its parent. One that was added in the running layout and not
  // measured since keeps its request, as do those in it, or it would never have a size.
  class Placing {
   public:
    explicit Placing(const View& view);
    ~Placing();
    Placing(const Placing&) = delete;
    Placing& operator=(const Placing&) = delete;

   private:
    LayoutRequests* requests_ = nullptr;
  };
  static bool isKept();

  // Around the measuring of a view right before it gets its place, as its size came from its cache
  // or a grid has it fill its cells. Its parent has its own size already, from before a view was
  // added in the running layout. So that one is still new after it was measured here, and asks
  // again. One that is added in here is not, or a group that has others in it each time it is
  // measured would ask forever.
  class MeasuringLate {
   public:
    explicit MeasuringLate(const View& view);
    ~MeasuringLate();
    MeasuringLate(const MeasuringLate&) = delete;
    MeasuringLate& operator=(const MeasuringLate&) = delete;

   private:
    LayoutRequests* const requests_;
    const bool wasLate_;
  };
  static bool isMeasuringLate(const View& view);
  static bool isStillNew(const View& view);

  // A table that is asked has all its rows ask too. Once the request of a table is done with, those
  // that have had their places would keep theirs, and nothing would hear of the next one in them.
  // They are still measured again the next time, as they have forgotten their sizes.
  // One that asked by itself keeps it for the end of the layout. Does nothing for another view.
  static void forgetRequestOfRows(View& view);

 private:
  bool hasRequestOf(const View& view) const;
  View* startOfRequest(View& view) const;
  void requestAgain();

  View& root_;
  LayoutRequests* const outer_;
  const uint64_t id_;
  // The one before asked for this one. As in Android, all requests in it are for the next one then,
  // also those of views that get their places after that.
  bool isSecond_;
  bool keeping_ = false;
  bool measuringLate_ = false;
  bool requesting_ = false;
  bool finished_ = false;
  // Null for one that was destroyed.
  std::vector<View*> views_;
};

}  // namespace hydroid::view
