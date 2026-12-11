#!/bin/bash
# Room server (Godot, port 8081) and update server (Caddy, port 8080, the one
# fly.io talks to). If either stops, stop the machine so fly.io restarts it.
mkdir -p /data/files
godot --headless --path /srv/game --script res://net/room_server.gd -- port=8081 &
caddy run --config /srv/Caddyfile --adapter caddyfile &
wait -n
exit 1
