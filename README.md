# hydroid-view

Android's view system on UIKit, GTK4 and WinUI 3: the same layouts give the same positions as on
Android. Resources come from [hydroid-res](https://github.com/i-technika/hydroid-res).

**In development.** Nothing here is ready to use yet.

- A Hydroid view is a view of its platform: on iOS `HView` inherits `UIView`. It can sit in an
  existing screen, and a Hydroid layout can hold the platform's own views.
- Measuring and layout are one C++ library, `core/`, that knows no UI framework. Each platform adds
  the views that use it; `ios/` has those for iOS, in Swift.

## Building

The core and its tests need CMake 3.24 or later and a C++17 compiler:

```
cmake --preset debug
cmake --build --preset debug
ctest --preset debug
```

The views for iOS are a Swift package (iOS 13 or later), which compiles the core itself:

```
xcodebuild test -scheme hydroid-view -destination 'platform=iOS Simulator,name=iPhone 16'
```

## License

Apache License 2.0. See [LICENSE](LICENSE). The layouts are ported from the Android Open Source
Project; [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) has its notice.
