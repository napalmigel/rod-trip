#!/bin/sh
# A screenshot of the game as it is now (the first one asked for can be a frame or two old), once it's written: its path.
#   sh tools/dev/shot.sh
cd "$(dirname "$0")/../.." || exit 1
python tools/dev/mcp.py screenshot '{}' > /dev/null
sleep 0.4
f=$(python tools/dev/mcp.py screenshot '{}')
for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$f" ] && break; sleep 0.3; done
sleep 0.4
echo "$f"
