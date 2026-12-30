#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -eu
shortcut=/mnt/us/documents/Leaf.sh
if [ -d /tmp/leaf-session ]; then
    echo "Exit Leaf before removing or upgrading it." >&2
    exit 1
fi
# Only our exact scriptlet is managed outside the package.
if [ -f "$shortcut" ] && [ ! -L "$shortcut" ] && cmp -s scriptlets/Leaf.sh "$shortcut"; then
    rm -f "$shortcut"
fi
