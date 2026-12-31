// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, View of AOSP's android17-qpr2-release.

#pragma once

#include <cstdint>
#include <memory>
#include <unordered_map>

#include "hydroid/view/Int.h"
#include "hydroid/view/LayoutDirection.h"
#include "hydroid/view/LayoutParams.h"
#include "hydroid/view/MeasureSpec.h"

namespace hydroid::view {

class ViewGroup;

// With the values of View.VISIBLE, INVISIBLE and GONE.
enum class Visibility : int32_t { Visible = 0, Invisible = 4, Gone = 8 };

// The size and position of a view, which android.view.View has the names and the rules of. All
// sizes are in pixels.
//
// This is not the view on the screen: that is a view of the platform (a UIView), which has one of
// these and keeps the tree of these the same as the tree of its own. So a View owns neither its
// parent nor its children, and one that is destroyed leaves both. All use is on the UI thread.
//
// During measure() and layout() views may be added, removed and destroyed, and have other params.
// Only one that is itself being measured or laid out, as the parent of one that is, or a Flow while
// one that it is about is measured, must not be destroyed, nor one from its own
// onVisibilityChanged() or getBaseline(), nor one that is being told something, as a Placeholder in
// setContentId(), or is above such a one.
//
// What Android throws an exception for throws one here: std::logic_error or a subclass.
class View {
 public:
  View() = default;
  View(const View&) = delete;
  View& operator=(const View&) = delete;
  virtual ~View();

  static constexpr int32_t kNoId = -1;

  void setId(int32_t id) { id_ = id; }
  int32_t getId() const { return id_; }
  // This view or the first one in it with the id, or null.
  View* findViewById(int32_t id) { return id == kNoId ? nullptr : findViewTraversal(id); }

  ViewGroup* getParent() const { return parent_; }

  // `params` stays the caller's too, as in Android: after a change to it, set it again.
  void setLayoutParams(std::shared_ptr<LayoutParams> params);
  const std::shared_ptr<LayoutParams>& getLayoutParams() const { return params_; }

  virtual void setVisibility(Visibility visibility);
  Visibility getVisibility() const { return visibility_; }

  void setMinimumWidth(int32_t width);
  void setMinimumHeight(int32_t height);
  int32_t getMinimumWidth() const { return minWidth_; }
  int32_t getMinimumHeight() const { return minHeight_; }

  void setPadding(int32_t left, int32_t top, int32_t right, int32_t bottom);
  void setPaddingRelative(int32_t start, int32_t top, int32_t end, int32_t bottom);
  Int getPaddingLeft();
  Int getPaddingTop() const { return paddingTop_; }
  Int getPaddingRight();
  Int getPaddingBottom() const { return paddingBottom_; }
  Int getPaddingStart() { return isLayoutRtl() ? getPaddingRight() : getPaddingLeft(); }
  Int getPaddingEnd() { return isLayoutRtl() ? getPaddingLeft() : getPaddingRight(); }

  void setLayoutDirection(LayoutDirection direction);
  LayoutDirection getRawLayoutDirection() const { return rawDirection_; }
  // Ltr or Rtl. Ltr until it is resolved. That is once it is set, for one that is inherited as the
  // view comes into a parent whose own is resolved, or gets another one from
  // setInheritedLayoutDirection(), and in measure() at the latest. A view that leaves its parent
  // keeps the inherited one until it is in a parent again, or is measured with a layout requested
  // or for another size.
  LayoutDirection getLayoutDirection() const { return direction_; }
  bool isLayoutRtl() const { return direction_ == LayoutDirection::Rtl; }
  bool isLayoutDirectionInherited() const { return rawDirection_ == LayoutDirection::Inherit; }
  // What a view with no parent here inherits: that of the platform's view it is in.
  void setInheritedLayoutDirection(LayoutDirection direction);
  // What LayoutDirection::Locale is, for all views. Views already resolved keep theirs.
  static void setLocaleLayoutDirection(LayoutDirection direction);
  virtual bool resolveRtlPropertiesIfNeeded();
  virtual void resetRtlProperties();

  void measure(MeasureSpec widthSpec, MeasureSpec heightSpec);
  Int getMeasuredWidth() const { return measuredWidth_ & kMeasuredSizeMask; }
  Int getMeasuredHeight() const { return measuredHeight_ & kMeasuredSizeMask; }
  Int getMeasuredWidthAndState() const { return measuredWidth_; }
  Int getMeasuredHeightAndState() const { return measuredHeight_; }
  // The state of the width in the top byte and that of the height in the second lowest.
  int32_t getMeasuredState() const;

  void layout(Int left, Int top, Int right, Int bottom);
  Int getLeft() const { return left_; }
  Int getTop() const { return top_; }
  Int getRight() const { return right_; }
  Int getBottom() const { return bottom_; }
  Int getWidth() const { return right_ - left_; }
  Int getHeight() const { return bottom_ - top_; }

  // Measures and lays out again, this view and those above it, the next time. As in Android, that
  // is lost during a measure(), and during a layout() if this view still gets its place in that, or
  // gets it again as layout() is called for it or for one that it is in.
  // For any other view layout() asks the platform again at its end, unless the view is gone or in
  // one that is, as the request goes on once that is shown. In the layout() that follows from that
  // all requests are for the one after it. Only that of a view that gets its place after it asked
  // is lost, if the view, or one that it is in, is hidden or leaves later in the same layout().
  virtual void requestLayout();
  void forceLayout();
  // Forgets the sizes measured before, as something in this view has changed.
  virtual void clearMeasureCache() { measureCache_.clear(); }
  bool isLayoutRequested() const { return forceLayout_; }

  // From the top of the view to the baseline of its text, or -1.
  virtual int32_t getBaseline() { return -1; }

 protected:
  // Has to call setMeasuredDimension.
  virtual void onMeasure(MeasureSpec widthSpec, MeasureSpec heightSpec);
  virtual void onLayout(bool /*changed*/, Int /*left*/, Int /*top*/, Int /*right*/,
                        Int /*bottom*/) {}
  virtual void onSizeChanged(Int /*width*/, Int /*height*/, Int /*oldWidth*/, Int /*oldHeight*/) {}
  virtual void onRtlPropertiesChanged(LayoutDirection) {}
  // For the platform to show or hide its own view, as a group may do this to its children.
  virtual void onVisibilityChanged() {}
  // The view has a new position or size, for the platform to give its own view.
  virtual void onFrameChanged() {}
  // requestLayout() has come to this view and it has no parent here, so the platform has to see to
  // it that measure() and layout() are called. It may come more than once until then. After
  // a measure() that no layout() has followed it comes again for the next request, as the size that
  // gave may be an old one now. During layout() it only comes at the end, for the requests that are
  // not lost, as requestLayout() has it. As Android, the platform can call both at once then, but
  // has to wait with it for its next frame if that happens again, as a view may ask every time.
  virtual void onRootLayoutRequested() {}

  virtual View* findViewTraversal(int32_t id) { return id == id_ ? this : nullptr; }

  void setMeasuredDimension(Int width, Int height);
  virtual Int getSuggestedMinimumWidth() { return minWidth_; }
  virtual Int getSuggestedMinimumHeight() { return minHeight_; }

 private:
  friend class LayoutRequests;
  friend class TableLayout;
  friend class ViewGroup;

  static constexpr int32_t kUndefinedPadding = std::numeric_limits<int32_t>::min();

  // Holds what is requested in the tree of a view for as long as requestOnce() makes its change.
  class OneRequest {
   public:
    explicit OneRequest(View& view);
    OneRequest(const OneRequest&) = delete;
    OneRequest& operator=(const OneRequest&) = delete;
    void done();

   private:
    friend class View;
    // Null in another one, and once the root is gone.
    View* root_;
    bool hasRequest_ = false;
  };

  // Has the platform hear only once of all that `change` requests in the tree of this view, and
  // only when it is done. One that lays out at once would else do so while some have their new
  // direction and others do not, and nothing would ask for those again. It also hears of it where
  // `change` has failed, as nothing may ask again then either.
  template <typename Change>
  void requestOnce(const Change& change) {
    OneRequest request(*this);
    try {
      change();
    } catch (...) {
      request.done();
      throw;
    }
    request.done();
  }
  void tellPlatform();

  bool resolveLayoutDirection();
  void resolvePadding();
  void setResolvedPadding(Int left, Int top, Int right, Int bottom);
  void layoutInTree(Int left, Int top, Int right, Int bottom);
  bool setFrame(Int left, Int top, Int right, Int bottom);

  int32_t id_ = kNoId;
  ViewGroup* parent_ = nullptr;
  std::shared_ptr<LayoutParams> params_;
  Visibility visibility_ = Visibility::Visible;

  Int left_, top_, right_, bottom_;
  Int minWidth_, minHeight_;

  Int paddingLeft_, paddingTop_, paddingRight_, paddingBottom_;
  Int userPaddingLeft_, userPaddingRight_;
  Int paddingStart_ = kUndefinedPadding;
  Int paddingEnd_ = kUndefinedPadding;
  bool paddingResolved_ = false;

  LayoutDirection rawDirection_ = LayoutDirection::Inherit;
  LayoutDirection rootDirection_ = LayoutDirection::Ltr;
  LayoutDirection direction_ = LayoutDirection::Ltr;
  bool directionResolved_ = false;

  Int measuredWidth_, measuredHeight_;
  MeasureSpec oldWidthSpec_ = MeasureSpec::fromBits(std::numeric_limits<int32_t>::min());
  MeasureSpec oldHeightSpec_ = MeasureSpec::fromBits(std::numeric_limits<int32_t>::min());
  std::unordered_map<uint64_t, uint64_t> measureCache_;
  bool measuredDimensionSet_ = false;
  bool measureNeededBeforeLayout_ = false;
  bool layoutRequired_ = false;
  bool forceLayout_ = false;
  // The same for measure(), but nothing has requested it, so a request in the view still goes on to
  // its parent.
  bool forceMeasure_ = false;
  // The next request matters even if this view has one already: measure() is done or has failed and
  // layout() is not, or the view has left its parent with it. The platform has to hear of it then
  // if this is a root, and any other view has to forget the sizes it was measured for since.
  bool onlyMeasured_ = false;
  // The one that holds the requests of this root now, if any.
  OneRequest* oneRequest_ = nullptr;
  // The last layout() of this root asked for the next one.
  bool askedByLayout_ = false;
  // The layout() that was running when this view was added, if it was not measured since, or 0.
  uint64_t addedInLayout_ = 0;
  // This view was added as a group had its late onMeasure() in that layout(), which measures it
  // too.
  bool addedInLateMeasure_ = false;
};

}  // namespace hydroid::view
