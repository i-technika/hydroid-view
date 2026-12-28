// Copyright (C) 2017 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Chain and ChainHead of ConstraintLayout 2.2.2.

#pragma once

#include <cstddef>

#include "ConstraintWidgetContainer.h"
#include "LinearSystem.h"

namespace hydroid::view::constraint {

// Adds what holds the widgets of a chain together: those from `first` on that are connected to each
// other both ways.
void applyChainConstraints(ConstraintWidgetContainer& container, LinearSystem& system,
                           ConstraintWidget& first, size_t orientation);

}  // namespace hydroid::view::constraint
