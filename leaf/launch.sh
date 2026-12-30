#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Derived from the KOReader contributors' platform/kindle/koreader.sh
# https://github.com/koreader/koreader/blob/efe768eaee61c6028456fdb847ee21bf310528a9/platform/kindle/koreader.sh
# Leaf modifications, 2026-12-29. License in COPYING.
# Scriptlet only. Leave the Amazon framework, firewall, PIN and updates alone.
# Do not replace any resource, launcher or script in the shared runtime.
export LC_ALL="en_US.UTF-8"
export KOREADER_DIR=/mnt/us/koreader
export KO_HOME=/mnt/us/leaf/state
export STARDICT_DATA_DIR="data/dict"
export EXT_FONT_DIR="/usr/java/lib/fonts;/mnt/us/fonts;/var/local/font/mnt;/mnt/us/linkfonts/fonts"
export STOP_FRAMEWORK=no AWESOME_STOPPED=no CVM_STOPPED=no VOLUMD_STOPPED=no
export PILLOW_HARD_DISABLED=no
app=/mnt/us/leaf
lock=/tmp/leaf-session
umask 077

report() {
    eips 0 1 "Leaf: $1" >/dev/null 2>&1 || :
    exit 1
}

# Only use a single, live, named process. Leave pre-existing suspensions alone.
find_running() {
    p=$(pidof "$1") || return 1
    case "$p" in ''|*[!0-9]*|0|1) return 1 ;; esac
    read -r n cmd state rest <"/proc/$p/stat" || return 1
    [ "$n" = "$p" ] && [ "$cmd" = "($1)" ] || return 1
    case "$state" in S|R|D|I) printf '%s\n' "$p";; *) return 1 ;; esac
}
send_signal() {
    kill "-$1" "$2"
}
resume() {
    # A replacement process with a recycled PID does not belong to us.
    read -r n cmd state rest <"/proc/$1/stat" || return
    [ "$n" = "$1" ] && [ "$cmd" = "($2)" ] && send_signal CONT "$1"
}
restore() {
    status_code=$?
    trap - EXIT
    trap '' HUP INT TERM
    if [ "$AWESOME_STOPPED" = yes ]; then resume "$wm" awesome; fi
    if [ "$PILLOW_HARD_DISABLED" = yes ]; then
        lipc-set-prop com.lab126.pillow disableEnablePillow enable
    fi
    if [ "$restart_bar" = yes ]; then start statusbar; fi
    if [ "$VOLUMD_STOPPED" = yes ]; then resume "$volume" volumd; fi
    rmdir "$lock"
    # The scriptlet host refreshes Kindle Home on return.
    if [ "$status_code" -ne 0 ]; then report "Unable to open. See leaf/session.log"; fi
    exit 0
}

# Define the entire session before temporarily pausing any process. This keeps
# cleanup in memory even if the backing USB filesystem later goes missing.
run_leaf() {
    if [ -f /var/local/system/userpasswdenabled ]; then report "This build does not support a device PIN."; fi
    [ -d /etc/upstart ] && grep -q '^Kindle 5\.' /etc/prettyversion.txt || report "Unsupported Kindle software."
    command -v lipc-set-prop >/dev/null && command -v pidof >/dev/null || report "Missing device tools."
    if pidof reader.lua >/dev/null 2>&1 || pidof luajit >/dev/null 2>&1; then report "Another reader is open."; fi
    cd "$KOREADER_DIR" || report "Reader files missing."
    [ -x ./luajit ] && [ -r ./setupkoenv.lua ] && [ -d ./frontend ] &&
        [ -r "$app/reader.lua" ] || report "Missing reader files."
    mkdir -p "$KO_HOME" || report "Cannot save settings."
    wm=$(find_running awesome) || report "Display busy."
    volume=
    if [ -e /etc/upstart/volumd.conf ] || [ -e /etc/init.d/volumd ]; then
        volume=$(find_running volumd) || report "USB busy."
    fi
    mkdir "$lock" || report "Already open."
    restart_bar=no
    trap restore EXIT
    trap 'exit 1' HUP INT TERM
    # A single diagnostic log lives with Leaf. No shared configuration writes.
    exec >"$app/session.log" 2>&1
    if [ -n "$volume" ]; then
        VOLUMD_STOPPED=yes
        send_signal STOP "$volume" || exit 1
    fi
    if [ -f /etc/upstart/statusbar.conf ] && status statusbar | grep -q 'start/running'; then
        restart_bar=yes
        stop statusbar || exit 1
    fi
    PILLOW_HARD_DISABLED=yes
    lipc-set-prop com.lab126.pillow disableEnablePillow disable || exit 1
    AWESOME_STOPPED=yes
    send_signal STOP "$wm" || exit 1
    ./luajit /mnt/us/leaf/reader.lua
    exit "$?"
}
run_leaf
