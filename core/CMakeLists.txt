# Package.swift compiles every .cpp file of src/ too.
add_library(hydroid-view-core
  src/MeasureSpec.cpp
  src/hydroid_view.cpp)
add_library(hydroid::view-core ALIAS hydroid-view-core)
target_include_directories(hydroid-view-core PUBLIC include)
target_compile_features(hydroid-view-core PUBLIC cxx_std_17)
hydroid_view_set_warnings(hydroid-view-core)
