cmake_minimum_required(VERSION 3.24)

# The version is that of core/include/hydroid/view/Version.h, as the Swift package compiles the same
# headers with no CMake to generate one.
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS core/include/hydroid/view/Version.h)
file(STRINGS core/include/hydroid/view/Version.h hydroid_view_version_line
  REGEX "^#define HYDROID_VIEW_VERSION ")
if(NOT hydroid_view_version_line MATCHES "\"([0-9]+\\.[0-9]+\\.[0-9]+)\"")
  message(FATAL_ERROR "Version.h has no HYDROID_VIEW_VERSION \"major.minor.patch\"")
endif()

project(hydroid-view
  VERSION ${CMAKE_MATCH_1}
  DESCRIPTION "Android's view system for Hydroid (UIKit, GTK4, WinUI 3)"
  LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

option(HYDROID_VIEW_BUILD_TESTS "Build the tests of the view core" ${PROJECT_IS_TOP_LEVEL})
option(HYDROID_VIEW_WARNINGS_AS_ERRORS "Treat compiler warnings as errors" OFF)

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(CompilerWarnings)

add_subdirectory(core)

if(HYDROID_VIEW_BUILD_TESTS)
  enable_testing()
  include(Dependencies)
  add_subdirectory(tests)
endif()
