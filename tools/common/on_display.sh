#!/bin/bash
# Run a command that needs a screen on a virtual one of its own.
#   tools/common/on_display.sh godot --path . --rendering-method mobile ...
# SCREEN=1600x720 sets its size. SNAPSHOT=/path.png keeps a picture of the screen, taken every few seconds.
display=$((200 + ($$ % 20000)))
server= child=
trap 'kill $child $server 2>/dev/null' EXIT
trap 'exit 143' TERM INT HUP
# -terminate: the server also quits by itself once its last client is gone, so
# nothing stays behind even if this shell is killed outright.
Xvfb ":$display" -screen 0 "${SCREEN:-1920x1080}x24" -nolisten tcp -terminate >/dev/null 2>&1 &
server=$!
for _ in $(seq 80); do
  [ -S "/tmp/.X11-unix/X$display" ] && break
  sleep 0.1
done
DISPLAY=":$display" "$@" &
child=$!
while [ -n "$SNAPSHOT" ] && kill -0 "$child" 2>/dev/null; do
  sleep 2
  import -display ":$display" -window root "png:$SNAPSHOT.new" 2>/dev/null && mv "$SNAPSHOT.new" "$SNAPSHOT"
done
wait "$child"
