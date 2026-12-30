#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -eu
cd "$(dirname "$0")"
export DISPLAY=:0
export LEAF_APP_DIR="$PWD/leaf"
exec /bin/sh "$LEAF_APP_DIR/launch.sh" </dev/null >/dev/null 2>&1
