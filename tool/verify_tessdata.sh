#!/usr/bin/env bash
# Verifies that every model named in assets/tessdata_config.json exists in
# assets/tessdata/ and has a plausible size (tessdata_fast models are > 500 KB).
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PYEOF'
import json, os, sys

config = json.load(open("assets/tessdata_config.json", encoding="utf-8"))
files = config.get("files", [])
if not files:
    sys.exit("assets/tessdata_config.json lists no files")
bad = False
for name in files:
    path = os.path.join("assets", "tessdata", name)
    size = os.path.getsize(path) if os.path.exists(path) else -1
    print(f"{name}: {size} bytes")
    if size < 500_000:
        print(f"ERROR: {path} is missing or too small", file=sys.stderr)
        bad = True
required = {"ara.traineddata", "fra.traineddata", "eng.traineddata"}
if not required.issubset(set(files)):
    print("ERROR: tessdata_config.json must list ara, fra and eng", file=sys.stderr)
    bad = True
sys.exit(1 if bad else 0)
PYEOF
