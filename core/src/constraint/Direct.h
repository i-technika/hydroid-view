// Copyright (C) 2020 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Direct of ConstraintLayout 2.2.2.

#pragma once

#include "ConstraintWidgetContainer.h"

namespace hydroid::view::constraint {

// Gives a final position to the widgets that need no solver for that, as what they are connected to
// has one, and measures them where that is needed for it.
void solveDirectly(ConstraintWidgetContainer& container);

}  // namespace hydroid::view::constraint
