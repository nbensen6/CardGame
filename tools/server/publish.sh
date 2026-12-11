#!/bin/bash
# Called by tools\export.cmd after it uploads a new game file and its
# description: make that the version players update to, and keep only the two
# newest game files on the volume.
set -e
stamp="$1"
mv "/data/latest-$stamp.json" /data/latest.json
ls -t /data/files/*.pck 2>/dev/null | tail -n +3 | xargs -r rm -f
echo "published $stamp"
