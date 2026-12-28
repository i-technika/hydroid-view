# Package.swift compiles every .cpp file of src/ too.
add_library(hydroid-view-core
  src/FrameLayout.cpp
  src/Gravity.cpp
  src/GridLayout.cpp
  src/LayoutParams.cpp
  src/LinearLayout.cpp
  src/MeasureSpec.cpp
  src/RelativeLayout.cpp
  src/TableLayout.cpp
  src/TableRow.cpp
  src/View.cpp
  src/ViewGroup.cpp
  src/hydroid_view.cpp
  src/hydroid_view_views.cpp)
add_library(hydroid::view-core ALIAS hydroid-view-core)
target_include_directories(hydroid-view-core PUBLIC include)
target_compile_features(hydroid-view-core PUBLIC cxx_std_17)
hydroid_view_set_warnings(hydroid-view-core)
