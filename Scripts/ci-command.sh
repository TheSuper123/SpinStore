#!/usr/bin/env bash
# Keep the original exit status. Mirror the first compiler/test diagnostics in the Checks API.
set -euo pipefail
log=$(mktemp)
trap 'rm -rf "$log"' EXIT
if "$@" 2>&1 | tee "$log"; then exit 0; else status=$?; fi
python3 - "$log" <<'PY'
import re, sys
seen = set()
with open(sys.argv[1], errors="replace") as log:
    for line in log:
        message = line.strip()
        if not re.search(r"error:|Fatal error|Precondition failed|Assertion failed|failed to (?:install|launch)|encountered an error|early unexpected exit|testing failed|Undefined symbols|\*\* .* FAILED \*\*|^ld: ", message, re.I):
            continue
        if message in seen or "://" in message or len(message) > 800:
            continue
        seen.add(message)
        print("::error::" + message.replace("%", "%25").replace("\r", "%0D"))
        if len(seen) == 7:
            break
PY
exit "$status"
