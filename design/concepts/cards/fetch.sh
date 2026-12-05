#!/bin/sh
# Wait for and download every task in deck/tasks.txt that isn't downloaded yet.
# Each lands in deck/<card_id>.png (later versions: <card_id>_v2.png ...), raw in deck/_raw/<task>/.
export PATH="/c/Program Files/nodejs:$APPDATA/npm:$PATH"
cd "/g/Co Op Game" || exit 1
D=design/concepts/cards/deck
while read -r CARD ID; do
  [ -d "$D/_raw/$ID" ] && continue
  ST=$(meshy image-to-image wait "$ID" --format json --no-update-check 2>&1 | grep -o '"status": "[A-Z]*"' | head -1)
  meshy download --resource image-to-image --task-id "$ID" --kind image --output-dir "$D/_raw/$ID" --workspace "G:\Co Op Game" --format json --no-update-check >/dev/null 2>&1 || { echo "$CARD $ID download failed ($ST)"; continue; }
  OUT="$D/$CARD.png"; n=2; while [ -e "$OUT" ]; do OUT="$D/${CARD}_v$n.png"; n=$((n+1)); done
  cp "$D/_raw/$ID/image_0.png" "$OUT" && echo "$CARD -> $OUT"
done < "$D/tasks.txt"
