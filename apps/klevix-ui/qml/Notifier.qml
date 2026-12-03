// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Klembyte

pragma Singleton

import QtQuick

QtObject {
    // tone: "good" (default), "warning" or "bad"
    signal show(string text, string tone)
}
