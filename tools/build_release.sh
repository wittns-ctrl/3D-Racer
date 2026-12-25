#!/bin/bash
# Builds the game for everyone, without the cars and tracks that may not be shared.
# Run it from anywhere: tools/build_release.sh            (Linux and Windows)
#                       tools/build_release.sh Android    (only that one)
# The results are in build/. Needs Godot's export templates.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
forbidden='ferrari_296|mustang_gt3|kia_k4|monaco|nurburgring|suzuka|silverstone|tracks/spa|motor_city'

for name in "${@:-Linux Windows}"; do for system in $name; do
	folder=build/${system,,}
	rm -rf "$folder"
	mkdir -p "$folder"
	# Godot doesn't have to look for pictures and models in here.
	touch build/.gdignore
	echo "Building $system..."
	godot --headless --path . --export-release "$system" > "build/${system,,}.log" 2>&1 || true
	grep -A8 "ERROR" "build/${system,,}.log" || true
	if [ "$system" = Android ]; then
		packed=$folder/asphalt_redline.apk
		files=$(unzip -l "$packed")
	else
		packed=$folder/asphalt_redline.pck
		files=$(strings -n 8 "$packed" | grep '^\(res://\)\?\(assets\|scenes\|resources\|\.godot/imported\|\.godot/exported\)/' || true)
	fi
	[ -s "$packed" ] || { echo "$system was not built"; exit 1; }
	if grep -E "$forbidden" <<< "$files"; then
		echo "STOP: these files may not be shared"
		exit 1
	fi
	if [ "$system" != Android ]; then
		cp tools/README_PLAYERS.txt "$folder/README.txt"
		zip=$PWD/build/asphalt_redline_${version}_${system,,}.zip
		rm -f "$zip"
		(cd "$folder" && zip -q -r "$zip" .)
		echo "Ready: $zip"
	fi
done; done
