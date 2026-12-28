include(FetchContent)

# Of the tests alone: the view core depends on nothing. Pinned, whatever the machine has installed.
set(FETCHCONTENT_TRY_FIND_PACKAGE_MODE NEVER)
set(INSTALL_GTEST OFF)
set(BUILD_GMOCK OFF)
set(gtest_force_shared_crt ON)
set(CMAKE_POLICY_DEFAULT_CMP0077 NEW)
FetchContent_Declare(googletest
  GIT_REPOSITORY https://github.com/google/googletest.git
  GIT_TAG        v1.15.2
  GIT_SHALLOW    TRUE)
FetchContent_MakeAvailable(googletest)
