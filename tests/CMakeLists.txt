include(GoogleTest)

add_executable(hydroid-view-tests
  CApiTest.cpp
  ConstraintLayoutTest.cpp
  ConstraintWidgetTest.cpp
  FrameLayoutTest.cpp
  GoldenTest.cpp
  GravityTest.cpp
  GridLayoutTest.cpp
  IntTest.cpp
  LayoutParamsTest.cpp
  LayoutPassTest.cpp
  LinearLayoutTest.cpp
  MeasureSpecTest.cpp
  RelativeLayoutTest.cpp
  TableLayoutTest.cpp
  ViewTest.cpp)
target_link_libraries(hydroid-view-tests PRIVATE hydroid::view-core GTest::gtest_main)
# ConstraintLayout's solver is not in the public headers.
target_include_directories(hydroid-view-tests PRIVATE ../core/src)
target_compile_definitions(hydroid-view-tests PRIVATE
  HYDROID_VIEW_GOLDEN_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../golden/data"
  HYDROID_VIEW_PROJECT_VERSION="${PROJECT_VERSION}")
hydroid_view_set_warnings(hydroid-view-tests)
gtest_discover_tests(hydroid-view-tests DISCOVERY_MODE PRE_TEST)

# hydroid_view.h has to compile in C99.
add_executable(hydroid-view-c-test CApiCTest.c)
target_link_libraries(hydroid-view-c-test PRIVATE hydroid::view-core)
set_target_properties(hydroid-view-c-test PROPERTIES
  C_STANDARD 99 C_STANDARD_REQUIRED ON C_EXTENSIONS OFF)
hydroid_view_set_warnings(hydroid-view-c-test)
add_test(NAME CApi.WorksFromC COMMAND hydroid-view-c-test)
