#!/bin/bash
# Legacy entry point. Keep the two path arguments and only emit XYZLCU's ZIP.
set -euo pipefail
exec bash "$(dirname "$0")/build_xyzlcu.sh" "$@"
