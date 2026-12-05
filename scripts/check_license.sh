#!/bin/bash
# scripts/check_license.sh – refuse to build if any .asm/.inc lacks the Kraftwerk MIT header
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
failed=0

while IFS= read -r -d '' f; do
  if ! grep -q "Peter Garba (pgarba/kraftwerk)" "$f"; then
    echo "MISSING Kraftwerk MIT header: $f"
    failed=1
  fi
done < <(find "$ROOT/antifobfusc" "$ROOT/tests" -name '*.asm' -o -name '*.inc' -print0)

if [ "$failed" -ne 0 ]; then
  echo "License audit failed."
  exit 1
fi
echo "License audit passed."
