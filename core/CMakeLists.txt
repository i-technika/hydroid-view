# Package.swift compiles every .cpp file of src/ too.
add_library(hydroid-view-core
  src/Barrier.cpp
  src/ConstraintHelper.cpp
  src/ConstraintLayout.cpp
  src/Flow.cpp
  src/FrameLayout.cpp
  src/Gravity.cpp
  src/GridLayout.cpp
  src/Guideline.cpp
  src/LayoutParams.cpp
  src/LayoutPass.cpp
  src/LayoutRequests.cpp
  src/LinearLayout.cpp
  src/MeasureSpec.cpp
  src/PlacedChildren.cpp
  src/Placeholder.cpp
  src/RelativeLayout.cpp
  src/TableLayout.cpp
  src/TableRow.cpp
  src/View.cpp
  src/ViewGroup.cpp
  src/constraint/ArrayRow.cpp
  src/constraint/Barrier.cpp
  src/constraint/Chain.cpp
  src/constraint/ConstraintAnchor.cpp
  src/constraint/ConstraintWidget.cpp
  src/constraint/ConstraintWidgetContainer.cpp
  src/constraint/Direct.cpp
  src/constraint/Flow.cpp
  src/constraint/Guideline.cpp
  src/constraint/LinearSystem.cpp
  src/constraint/SolverVariable.cpp
  src/constraint/VirtualLayout.cpp
  src/hydroid_view.cpp
  src/hydroid_view_views.cpp)
add_library(hydroid::view-core ALIAS hydroid-view-core)
target_include_directories(hydroid-view-core PUBLIC include)
target_compile_features(hydroid-view-core PUBLIC cxx_std_17)
if(NOT MSVC)
  # See src/constraint/FloatMath.h.
  target_compile_options(hydroid-view-core PRIVATE -ffp-contract=off)
endif()
hydroid_view_set_warnings(hydroid-view-core)
