#!/bin/sh
# One depth layer for a 3D rare, cut from a finished card painting by Meshy.
# Usage: sh layer.sh <card_id> <n> <painting.png> "<what this layer holds>"
# The painting is the only reference, so the layer keeps its style and layout.
# Prints and appends "<card_id>_<n> <task_id>" to crescendo-3d/tasks.txt.
export PATH="/c/Program Files/nodejs:$APPDATA/npm:$PATH"
cd "/g/Co Op Game" || exit 1
PRE="Redraw the reference image at exactly the same size, framing, position and scale, in exactly the same flat vector style. Everything must stay in the same place as in the reference."
for try in 1 2 3 4 5 6 7 8 9 10; do
  OUT=$(meshy image-to-image create --ai-model gpt-image-2-5-flare --aspect-ratio 3:4 --reference-image-urls "$3" --prompt "$PRE $4" --async --format json --no-update-check 2>&1)
  ID=$(printf '%s' "$OUT" | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const j=JSON.parse(s);if(j.ok)console.log(j.result.task_id||j.result.task.task_id);else console.log("ERR "+(j.error&&j.error.code)+" "+(j.error&&j.error.message))}catch(e){console.log("ERR "+s.slice(0,200))}})')
  case "$ID" in
    ERR*rate*|ERR*Pending*|ERR*pending*) echo "$1_$2 queue full, retry in 30s" >&2; sleep 30 ;;
    ERR*) echo "$1_$2 $ID"; exit 1 ;;
    *) mkdir -p design/concepts/cards/crescendo-3d; echo "$1_$2 $ID" | tee -a design/concepts/cards/crescendo-3d/tasks.txt; exit 0 ;;
  esac
done
exit 1
