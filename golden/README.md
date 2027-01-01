# Golden layouts

What Android does with random trees of views, for `tests/GoldenTest.cpp` to compare hydroid-view with,
and for `ios/Tests/HydroidViewTests/HGoldenTests.swift` to do so with the views of UIKit.
The app here has nothing in it but `LayoutDumpTest`, an instrumentation test that makes the trees, has
Android lay them out, and writes what came out to one file for each layout. The files are in `data/`.

## Making the files again

With an emulator or a device connected:

```
python scripts/pull_golden.py
```

It needs a JDK (`JAVA_HOME`) and the Android SDK (`ANDROID_HOME`) with the platform of
`app/build.gradle.kts`. The files in `data/` are of an emulator with the `google_apis` image of
API 37.2 (`CE4A.260930.018`) and a density of 420 dpi, and of ConstraintLayout 2.2.2. A tree only
depends on the name of its file and its number, and on the density for the default margins of a
GridLayout, so the same generator gives the same trees on such an emulator.

## The files

Each line is one of these.

- `C <number>`: a new tree.
- `X <why>`: there is nothing about this tree, as Android threw, did not come to an end or had another
  answer when asked again. A ConstraintLayout goes through what is connected to a view in the order of
  a `HashSet`. A tree that is only like that later has the layouts up to there.
- `V <depth> <kind> <token>...`: a view, in the last one before it that has a smaller depth by one. The
  kinds are those of `hydroid_view_kind`. Its tokens are to be applied in their order, and then it is
  added to its parent.
- `S <view> <token>...`: a change to a view, by its index in the tree. New layout params are set on the
  view after the last token.
- `A <parent> <index> <kind> <token>...`: a new view, as the child of a view at this index, or the last
  one for -1.
- `R <view>`: a view leaves its parent, with the views in it.
- `B <view> <parent> <index>`: a view leaves its parent if it has one, and comes into this one with the
  layout params it has.
- `M <width spec> <height spec> <width> <height>`: the first view is measured with these specs and laid
  out with the size it wants. The last two are that size, with the state.
- `F <frame>...`: where each view is then, as `left,top,right,bottom`. `-` is a view that is gone, and
  `.` one in a view that is gone, or that is not in the first view any more.

[differences.txt](differences.txt) has the layouts for which hydroid-view gives something else, and why.

A token is a letter and what goes with it. The numbers before a `=` are those of the enums of
`hydroid_view.h`.

| Token | What it sets |
| --- | --- |
| `L<width>,<height>,<area>,<baseline>` | what a leaf wants. With an area its height depends on its width, as that of a text |
| `l` | nothing, but the view requests a layout |
| `i<attr>=<int>`, `f<attr>=<float>` | a `hydroid_view_attr` |
| `P<left>,<top>,<right>,<bottom>`, `Q<start>,<top>,<end>,<bottom>` | the padding |
| `D<width>,<height>` | the size of the divider of a LinearLayout |
| `t<what>,<column>` | a `hydroid_view_table_column` |
| `w<attr>=<int>`, `x<attr>=<float>` | a `hydroid_view_flow_attr` |
| `I<id>,...` | the views a ConstraintHelper is about |
| `p<kind>,<width>,<height>` | new layout params, for the tokens after it |
| `a<attr>=<int>`, `b<attr>=<float>` | a `hydroid_view_params_attr` |
| `r<rule>=<subject>` | a rule of a RelativeLayout |
| `g0=<start>,<size>,<alignment>,<weight>`, `g1=...` | the rows and the columns in a GridLayout |
| `c<attr>=<int>`, `d<attr>=<float>`, `R<ratio>` | a `hydroid_view_constraint_attr`, and the ratio |
