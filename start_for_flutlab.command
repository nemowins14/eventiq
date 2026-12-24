#!/bin/bash
# Starts the EventIQ server and gives it a temporary public address for FlutLab.
# Use demo data only: anyone who has the address can open the server.
cd "$(dirname "$0")/backend" || exit 1
LOG=$(mktemp)
SERVER=""
TUNNEL=""

stop() {
  trap - EXIT INT TERM
  [ -n "$TUNNEL" ] && kill "$TUNNEL" 2>/dev/null
  [ -n "$SERVER" ] && kill "$SERVER" 2>/dev/null
  echo "Stopped."
  exit
}
trap stop EXIT INT TERM

if ! command -v cloudflared >/dev/null; then
  echo "cloudflared is missing. Install it with: brew install cloudflared"
  exit 1
fi

if curl -s -m 3 http://127.0.0.1:8000/health | grep -q eventiq; then
  echo "The server is already running."
else
  if [ ! -x venv/bin/python ]; then
    echo "First start: preparing Python (about a minute)..."
    python3 -m venv venv || exit 1
  fi
  venv/bin/python -m pip install -q -r requirements.txt || exit 1
  venv/bin/python -m uvicorn main:app --port 8000 --log-level warning &
  SERVER=$!
  for _ in {1..30}; do
    curl -s -m 2 http://127.0.0.1:8000/health | grep -q eventiq && break
    sleep 1
  done
  if ! curl -s -m 3 http://127.0.0.1:8000/health | grep -q eventiq; then
    echo "The server did not start. Read the message above. Is port 8000 already in use?"
    exit 1
  fi
fi

echo "Creating the public address..."
cloudflared tunnel --url http://127.0.0.1:8000 >"$LOG" 2>&1 &
TUNNEL=$!
URL=""
for _ in {1..40}; do
  URL=$(grep -oE 'https://[a-z0-9]+(-[a-z0-9]+)+\.trycloudflare\.com' "$LOG" | head -1)
  [ -n "$URL" ] && break
  kill -0 "$TUNNEL" 2>/dev/null || break
  sleep 1
done
if [ -z "$URL" ]; then
  echo "No address was created. Check the internet connection and try again. Details:"
  tail -5 "$LOG"
  exit 1
fi

printf '%s' "$URL" | pbcopy 2>/dev/null
echo
echo "=================================================================="
echo "  $URL"
echo "=================================================================="
echo "The address is copied. In the FlutLab app:"
echo "  1. Tap  Set backend address"
echo "  2. Delete the old address and paste this one"
echo "  3. Tap  Test and save  (wait 20 seconds and retry if it fails)"
echo
echo "Keep this window open. Press Ctrl+C to stop."
wait "$TUNNEL"
