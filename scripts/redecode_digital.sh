#!/bin/bash
# The data channels only of scripts/redecode.sh, which decodes a pass again (v1.20.0; this name since v1.8.0).
exec "$(dirname "$0")/redecode.sh" --data "$@"
