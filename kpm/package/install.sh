#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -eu
fail() { echo "Leaf OS - $*" >&2; exit 1; }
us=/mnt/us
shortcut=$us/documents/Leaf.sh
[ ! -d /tmp/leaf-session ] || fail 'Exit Leaf before installing.'
[ ! -f /var/local/system/userpasswdenabled ] || fail 'Devices with a PIN are unsupported. Keep your PIN enabled.'
[ -x "$us/koreader/luajit" ] && [ -r "$us/koreader/setupkoenv.lua" ] &&
    [ -d "$us/koreader/frontend" ] || fail 'Install KOReader in /mnt/us/koreader first.'
[ -r leaf/reader.lua ] && [ -r leaf/launch.sh ] && [ -r scriptlets/Leaf.sh ] ||
    fail 'Package is incomplete.'
[ ! -e "$us/leaf/launch.sh" ] && [ ! -e "$us/leaf/reader.lua" ] ||
    fail 'Existing USB install detected. Keep using the USB edition.'
[ -d "$us/documents" ] || fail 'Missing Kindle documents folder.'
[ ! -L "$shortcut" ] || fail 'Existing shortcut is a link.'
if [ -e "$shortcut" ]; then
    [ -f "$shortcut" ] && cmp -s scriptlets/Leaf.sh "$shortcut" ||
        fail 'Existing Leaf shortcut left untouched.'
fi
mkdir -p "$us/documents/Leaf"
if [ ! -e "$shortcut" ]; then
    # Publish a complete scriptlet only after a successful copy.
    tmp=$(mktemp "$us/documents/.leaf-kpm.XXXXXX") || fail 'Cannot stage shortcut.'
    trap 'rm -f "$tmp"' EXIT
    cp scriptlets/Leaf.sh "$tmp"
    mv "$tmp" "$shortcut"
fi
