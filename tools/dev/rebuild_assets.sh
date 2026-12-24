#!/bin/bash
# After a merge that touched generated files: every one of them built again from the generators (docs/trip/crew.md), ready to commit.
#   bash tools/dev/rebuild_assets.sh <python with numpy, pillow>
set -e
cd "$(dirname "$0")/../.."
"$1" tools/assets/build_props.py
"$1" tools/assets/build.py --no-render | tail -1
"$1" tools/make_sounds.py
git checkout -q -- mod/beamng_fishing/art/shapes/beamngFishing/hand_right.dae 2>/dev/null || true
