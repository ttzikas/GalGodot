#!/usr/bin/env bash
# Orchestrates the two-process live LAN WebSocket test on one machine.
# Usage (from godot/ folder): GODOT=godot4 bash tools/run_live_lan_test.sh
set -u
GODOT_BIN="${GODOT:-godot}"
HOST_LOG="$(mktemp -t tc_lan_host.XXXXXX.log)"
trap 'kill ${HOST_PID:-0} 2>/dev/null || true; rm -f "$HOST_LOG"' EXIT

"$GODOT_BIN" --headless --path . -s res://tests/test_lan_live.gd -- --role=host >"$HOST_LOG" 2>&1 &
HOST_PID=$!

CODE=""
for _ in $(seq 1 60); do
  CODE="$(grep -m1 'LAN_HOST_CODE=' "$HOST_LOG" | cut -d= -f2 | tr -d '\r\n' || true)"
  if [ -n "$CODE" ]; then break; fi
  sleep 0.1
done

if [ -z "$CODE" ]; then
  echo "Host failed to start:"; cat "$HOST_LOG"; exit 1
fi

echo "Host is listening. Joining with 8-character room code: $CODE"
"$GODOT_BIN" --headless --path . -s res://tests/test_lan_live.gd -- --role=client --code="$CODE"
CLIENT_RC=$?

wait "$HOST_PID"
HOST_RC=$?
cat "$HOST_LOG"

if [ "$CLIENT_RC" -eq 0 ] && [ "$HOST_RC" -eq 0 ]; then
  echo "LIVE TWO-PROCESS LAN WEBSOCKET TEST PASSED (room code $CODE)."
  exit 0
fi
echo "LIVE LAN TEST FAILED (client=$CLIENT_RC host=$HOST_RC)."
exit 1
