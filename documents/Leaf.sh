#!/bin/sh
# Name: Leaf
# Author: Leaf OS
# DontUseFBInk
# Icon: /mnt/us/leaf/leaf.png

# Ship in documents/ on a Kindle with scriptlet support. The scriptlet
# host waits for this script and returns to Kindle when the child exits.
if [ -r /mnt/us/leaf/launch.sh ]; then
    /bin/sh /mnt/us/leaf/launch.sh </dev/null >/dev/null 2>&1
else
    eips 0 1 "Leaf: missing launch files." >/dev/null 2>&1
    exit 1
fi
