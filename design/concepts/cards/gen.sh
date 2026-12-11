#!/bin/sh
# Card art generator (style B', Nick's Canva cards as reference).
# Usage: sh gen.sh <card_id> <extra_ref_or_-> "<scene>"
# Prints: <card_id> <task_id>   and appends it to deck/tasks.txt
export PATH="/c/Program Files/nodejs:$APPDATA/npm:$PATH"
cd "/g/Co Op Game" || exit 1
REF="G:/Co Op Game/design/concepts/cards/canva-originals/lily_pad.png,G:/Co Op Game/design/concepts/cards/canva-originals/tongue_snap.png"
[ "$2" != "-" ] && REF="$REF,$2"
STY="Make a new illustration in exactly the style of the first two reference images: flat vector shapes with no outlines, no texture noise, soft muted natural palette, pale misty background fading to darker foreground shapes, layered depth. Frog design: simple cute bright-green frog with a pale yellow belly and big round black eyes, no clothes or gear. Each character is shown whole (no cropped limbs, not hidden behind foreground), with a clear silhouette against a calmer background, about a quarter to a third of the frame. Portrait composition, full-bleed, no text, no letters, no border, no frame. New scene:"
for try in 1 2 3 4 5 6 7 8 9 10; do
  OUT=$(meshy image-to-image create --ai-model gpt-image-2-5-flare --aspect-ratio 3:4 --reference-image-urls "$REF" --prompt "$STY $3" --async --format json --no-update-check 2>&1)
  ID=$(printf '%s' "$OUT" | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const j=JSON.parse(s);if(j.ok)console.log(j.result.task_id||j.result.task.task_id);else console.log("ERR "+(j.error&&j.error.code)+" "+(j.error&&j.error.message))}catch(e){console.log("ERR "+s.slice(0,200))}})')
  case "$ID" in
    ERR*rate*|ERR*Pending*|ERR*pending*) echo "$1 queue full, retry in 30s" >&2; sleep 30 ;;
    ERR*) echo "$1 $ID"; exit 1 ;;
    *) mkdir -p design/concepts/cards/deck; echo "$1 $ID" | tee -a design/concepts/cards/deck/tasks.txt; exit 0 ;;
  esac
done
echo "$1 gave up (queue)"; exit 1
