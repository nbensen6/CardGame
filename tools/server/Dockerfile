# The online room server (game/net/room_server.gd), built by fly.io from the
# folder tools\deploy_server.cmd stages. Godot's official Linux build, run
# headless: it only moves game state, it never draws. Caddy serves updates.
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.7.1-stable
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates wget unzip caddy \
 && wget -q "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" -O /tmp/godot.zip \
 && unzip -q /tmp/godot.zip -d /tmp \
 && mv "/tmp/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm -rf /tmp/godot.zip /var/lib/apt/lists/*

WORKDIR /srv/game
COPY game/ /srv/game/
# Builds the class list the scripts find each other by.
RUN godot --headless --path /srv/game --import 2>&1 | tail -3; test -d /srv/game/.godot

# Caddy in front: game updates over HTTP, players' connections passed through.
COPY Caddyfile start.sh publish.sh /srv/
RUN sed -i 's/\r$//' /srv/start.sh /srv/publish.sh /srv/Caddyfile && chmod +x /srv/start.sh /srv/publish.sh

EXPOSE 8080
CMD ["/srv/start.sh"]
