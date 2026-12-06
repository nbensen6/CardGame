#!/bin/sh
# Painted card frame, one per hunter (Nick, 2026-12-06: "use meshy, go for it.
# make sure there is 2. one for frog and one for goblin with the colors
# matching to the current").
# Usage: sh frame.sh <id> <ref_png> "<accent words>"
# Creates the task, waits, downloads to frame/<id>.png (or _vN), logs tasks.txt.
export PATH="/c/Program Files/nodejs:$APPDATA/npm:$PATH"
cd "/g/Co Op Game" || exit 1
D=design/concepts/cards/frame
P="Redesign this trading card's FRAME as a high quality painted game asset, keeping the same layout and proportions as the reference card: rounded corners, a dark name plate across the top with a round cost socket at its left end, a big rectangular art window in the upper part, a dark rules panel in the lower part, and a small round gem socket in the bottom right corner. $3 Make it richer than the reference: subtle bevels on the rim, a soft inner highlight along the top edges, gentle painted texture and soft shading in the panels, small tasteful ornaments where the plates meet the rim, in the same soft flat-vector painted style as the art. Perfectly symmetrical left to right. IMPORTANT: the frame must be EMPTY. No text, no letters, no numbers, no words anywhere, no icons; the cost socket is an empty disc; the art window is filled with one flat solid pure magenta colour (#FF00FF) and nothing else; everything outside the card's rounded corners is flat solid pure magenta (#FF00FF) too. The card fills the whole image edge to edge, seen straight on, no perspective, no shadow outside the card."
OUT=""
for try in 1 2 3 4 5 6 7 8 9 10; do
  OUT=$(meshy image-to-image create --ai-model gpt-image-2-5-flare --aspect-ratio 3:4 --reference-image-urls "G:/Co Op Game/$D/$2" --prompt "$P" --async --format json --no-update-check 2>&1)
  ID=$(printf '%s' "$OUT" | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const j=JSON.parse(s);if(j.ok)console.log(j.result.task_id||j.result.task.task_id);else console.log("ERR "+(j.error&&j.error.code)+" "+(j.error&&j.error.message))}catch(e){console.log("ERR "+s.slice(0,200))}})')
  case "$ID" in
    ERR*rate*|ERR*Pending*|ERR*pending*) echo "$1 queue full, retry in 30s" >&2; sleep 30 ;;
    ERR*) echo "$1 $ID"; exit 1 ;;
    *) break ;;
  esac
done
echo "$1 $ID" | tee -a $D/tasks.txt
meshy image-to-image wait "$ID" --format json --no-update-check >/dev/null 2>&1
meshy download --resource image-to-image --task-id "$ID" --kind image --output-dir "$D/_raw/$ID" --workspace "G:\Co Op Game" --format json --no-update-check >/dev/null 2>&1 || { echo "$1 $ID download failed"; exit 1; }
O="$D/$1.png"; n=2; while [ -e "$O" ]; do O="$D/${1}_v$n.png"; n=$((n+1)); done
cp "$D/_raw/$ID/image_0.png" "$O" && echo "$1 -> $O"
