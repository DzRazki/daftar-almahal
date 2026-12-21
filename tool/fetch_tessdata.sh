#!/usr/bin/env bash
# Downloads the Tesseract language models listed in assets/tessdata_config.json
# into assets/tessdata/ and verifies them. Run it once before building locally
# (CI does the same). Usage: bash tool/fetch_tessdata.sh
set -euo pipefail
cd "$(dirname "$0")/.."
BASE="https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/main"
mkdir -p assets/tessdata
for language in ara fra eng; do
  file="assets/tessdata/${language}.traineddata"
  if [ ! -s "$file" ]; then
    curl --fail --location --retry 3 --output "$file" "$BASE/${language}.traineddata"
  fi
done
bash tool/verify_tessdata.sh
