#!/bin/bash
# Runs tools/checks.gd for every set of host rules, side by side. Fails if any check is wrong.
cd "$(dirname "$0")/.." || exit 1
d=$(mktemp -d); port=24880; pids=()
run() { port=$((port + 1)); timeout 170 godot --headless -- --server --port $port --bots 3 --checks "${@:2}" > "$d/$1" 2>&1 & pids+=($!); }
run weapons --rules weapons
run fists_kicks --rules fists,kicks
run kicks --rules kicks
run moves --rules fists,weapons,kicks
run arms --rules fists,weapons,kicks --arms
run bow --rules fists,weapons,kicks --bow
run duels --rules fists,weapons,kicks --duels
bad=0
for p in "${pids[@]}"; do wait "$p" || bad=1; done
for f in "$d"/*; do
	echo "== $(basename "$f")"; grep -E "^ok|^WRONG|wrong$|SCRIPT ERROR|Parse Error" "$f"
	grep -q "^0 wrong" "$f" && ! grep -qE "SCRIPT ERROR|Parse Error" "$f" || bad=1
done
rm -r "$d"
[ $bad = 0 ] && echo "All checks passed" || { echo "Something is wrong"; exit 1; }
