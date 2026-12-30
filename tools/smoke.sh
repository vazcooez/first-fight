#!/bin/bash
# Runs a 20 second bot match without graphics. Fails on any script error or if nobody moves.
cd "$(dirname "$0")/.." || exit 1
out=$(timeout 90 godot --headless -- --server --port "${PORT:-24799}" --bots 8 --map "${1:-0}" --mode "${2:-0}" --probe 20 2>&1)
code=$?
echo "$out"
[ $code -eq 0 ] || { echo "Match exited with code $code"; exit 1; }
if grep -qE 'SCRIPT ERROR|Parse Error|Resource file not found' <<<"$out"; then echo "Script errors in the match"; exit 1; fi
[ "$(grep -cE 'travel=[1-9]' <<<"$out")" -ge 4 ] || { echo "Bots did not move"; exit 1; }
echo "Smoke test passed"
