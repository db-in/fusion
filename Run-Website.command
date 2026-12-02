#!/usr/bin/env bash

ROOT="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$ROOT/Scripts/build-site.sh"

if [ ! -f "$SCRIPT" ]; then
  echo "Could not find the site build script: $SCRIPT"
  read -r -p "Press Enter to close."
  exit 1
fi

if ! command -v xcrun >/dev/null 2>&1; then
  echo "Xcode and its command line tools are required: xcode-select --install"
  read -r -p "Press Enter to close."
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 is required to serve the site: xcode-select --install"
  read -r -p "Press Enter to close."
  exit 1
fi

PORT="${PORT:-8080}"
URL="http://localhost:$PORT/fusion/"

RUNNING="$(lsof -nP -tiTCP:"$PORT" -sTCP:LISTEN 2>/dev/null)"
if [ -n "$RUNNING" ]; then
  echo "Restarting the local site on port $PORT so it serves the latest build."
  kill $RUNNING 2>/dev/null
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1 || break
    sleep 0.3
  done
  STILL_RUNNING="$(lsof -nP -tiTCP:"$PORT" -sTCP:LISTEN 2>/dev/null)"
  if [ -n "$STILL_RUNNING" ]; then
    kill -9 $STILL_RUNNING 2>/dev/null
    sleep 0.5
  fi
fi

cd "$ROOT" || exit 1
(until curl -s -o /dev/null "$URL"; do sleep 0.3; done; open "$URL") &
sh "$SCRIPT" --serve --port "$PORT"
