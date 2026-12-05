#!/bin/sh
# Runs every job in deck/jobs.tsv (id<TAB>who<TAB>scene) that has no task yet,
# BATCH at a time (Meshy allows 10 queued; the arena work needs room too),
# downloading each batch before the next. Safe to re-run: done ids are skipped.
cd "/g/Co Op Game/design/concepts/cards" || exit 1
BATCH=${BATCH:-9}
GD="G:/Co Op Game/design/concepts/cards/deck/goblin_design.png"
GB="The goblin looks exactly like the goblin in the third reference image (green skin, big pointed ears with orange insides, hair tuft, brass goggles on forehead, leather harness and tool belt, blue shorts, round blue tank jetpack), redrawn in the flat style."
NONE="No frog, no goblin and no people in this image; show only what is described."
touch deck/tasks.txt
n=0
while IFS="$(printf '\t')" read -r ID WHO SCENE; do
  [ -z "$ID" ] && continue
  grep -q "^$ID " deck/tasks.txt && continue
  case "$WHO" in
    goblin|both) sh gen.sh "$ID" "$GD" "$GB $SCENE" ;;
    none) sh gen.sh "$ID" - "$NONE $SCENE" ;;
    *) sh gen.sh "$ID" - "$SCENE" ;;
  esac
  n=$((n+1))
  if [ $n -ge "$BATCH" ]; then sh fetch.sh; n=0; fi
done < deck/jobs.tsv
sh fetch.sh
echo "BATCH RUN DONE"
