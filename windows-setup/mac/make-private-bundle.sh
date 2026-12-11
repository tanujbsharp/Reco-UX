#!/bin/bash
# Builds Reco-ThinkPad-Private.zip on the Mac that runs Reco:
#   .env               the API keys (same keys, nothing changes)
#   db/reco_db.sql     copy of the Reco database
#   db/celebrate.sql   copy of the Converse database (logins)
#   whisper/base.pt    the voice model, so the laptop doesn't download it
# The zip holds secrets and personal data. Move it by USB stick; never email,
# upload or commit it.
#
# Usage: windows-setup/mac/make-private-bundle.sh [output.zip]
set -euo pipefail

KIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$KIT_DIR/.." && pwd)"
OUT="${1:-$HOME/Downloads/Reco-ThinkPad-Private.zip}"
XAMPP_BIN="${XAMPP_BIN:-/Applications/XAMPP/xamppfiles/bin}"
MODEL="$HOME/.cache/whisper/base.pt"

[ -f "$REPO_ROOT/.env" ] || { echo "No .env in $REPO_ROOT" >&2; exit 1; }
[ -x "$XAMPP_BIN/mysqldump" ] || { echo "No mysqldump in $XAMPP_BIN (is XAMPP installed?)" >&2; exit 1; }
"$XAMPP_BIN/mysql" -u root -h 127.0.0.1 -e "SELECT 1" >/dev/null 2>&1 \
  || { echo "MySQL isn't running. Start it in XAMPP, then run this again." >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/db" "$STAGE/whisper"
cp "$REPO_ROOT/.env" "$STAGE/.env"

for DB in reco_db celebrate; do
  echo "Dumping $DB..."
  # No --routines: neither database has any, and this XAMPP's mysql.proc table is outdated.
  "$XAMPP_BIN/mysqldump" -u root -h 127.0.0.1 --single-transaction --quick --triggers \
    --hex-blob --skip-dump-date --default-character-set=utf8mb4 --net-buffer-length=262144 \
    "$DB" > "$STAGE/db/$DB.sql"
done

if [ -f "$MODEL" ]; then
  cp "$MODEL" "$STAGE/whisper/base.pt"
else
  echo "No voice model at $MODEL; the laptop will download it during setup."
fi

cat > "$STAGE/README.txt" <<'EOF'
PRIVATE: Reco demo laptop bundle

This zip holds Reco's API keys (.env), copies of the reco_db and celebrate
databases, and the voice model. Copy it to the laptop by USB stick and put it
in Downloads. windows-setup\1-Setup-Reco.bat finds it there.

Don't email it, upload it or commit it. Delete it from the USB stick afterwards.
EOF

rm -f "$OUT"
(cd "$STAGE" && zip -q -r -X "$OUT" .env README.txt db whisper)
echo "Wrote $OUT ($(du -h "$OUT" | cut -f1 | tr -d ' '))"
