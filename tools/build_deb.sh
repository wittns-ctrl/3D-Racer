#!/bin/bash
# Packs the Linux version as a .deb, for Ubuntu, Debian, Linux Mint and so on.
# tools/build_release.sh runs this after building Linux. By itself: tools/build_deb.sh
# It doesn't need Debian's own tools: a .deb is an "ar" file with two packed folders in it.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
game=build/linux
result=$PWD/build/asphalt_redline_${version}_ubuntu.deb
[ -s "$game/asphalt_redline.pck" ] || { echo "Build Linux first: tools/build_release.sh Linux"; exit 1; }
work=$(mktemp -d build/deb.XXXXXX)
trap 'rm -rf "$work"' EXIT
root=$work/root

# Where everything goes on the player's computer.
install -Dm755 "$game/asphalt_redline.x86_64" "$root/usr/lib/asphalt-redline/asphalt_redline.x86_64"
install -Dm644 "$game/asphalt_redline.pck" "$root/usr/lib/asphalt-redline/asphalt_redline.pck"
install -d "$root/usr/games"
ln -s ../lib/asphalt-redline/asphalt_redline.x86_64 "$root/usr/games/asphalt-redline"
install -Dm644 tools/linux/asphalt-redline.desktop "$root/usr/share/applications/asphalt-redline.desktop"
install -Dm644 CREDITS.md "$root/usr/share/doc/asphalt-redline/copyright"
for size in 48 64 128 256; do
	folder=$root/usr/share/icons/hicolor/${size}x${size}/apps
	install -d "$folder"
	magick assets/logo/icon.png -resize "${size}x${size}" -depth 8 -strip "$folder/asphalt-redline.png"
done

# What the package is, and what it needs. The game loads these libraries when it starts.
install -d "$work/control"
cat > "$work/control/control" <<END
Package: asphalt-redline
Version: $version
Section: games
Priority: optional
Architecture: amd64
Maintainer: wittns-ctrl <wittns-ctrl@users.noreply.github.com>
Installed-Size: $(du -sk --apparent-size "$root" | cut -f1)
Depends: libc6 (>= 2.28), libx11-6, libxcursor1, libxext6, libxi6, libxinerama1, libxrandr2, libxrender1, libxkbcommon0, libvulkan1, libfontconfig1, libudev1, libdbus-1-3, libpulse0
Recommends: mesa-vulkan-drivers, libasound2t64 | libasound2, libwayland-client0, libwayland-cursor0, libwayland-egl1, libdecor-0-0
Homepage: https://asphalt-redline.vercel.app
Description: free 3D racing game
 Race up to seven rivals on a circuit, a snowy mountain pass or a motorway,
 by day or by night. With 14 cars, a championship, medals and crashes that
 leave dents.
 .
 Needs graphics with Vulkan. This is a non-commercial fan game.
END
(cd "$root" && find usr -type f -exec md5sum {} + | sort -k2) > "$work/control/md5sums"

# Everything belongs to the system (root), whoever builds it.
pack() { tar -C "$1" --owner=0 --group=0 --numeric-owner --sort=name -cf - . | xz -T0 -6 > "$2"; }
chmod -R u=rwX,go=rX "$root" "$work/control"
pack "$work/control" "$work/control.tar.xz"
pack "$root" "$work/data.tar.xz"
echo 2.0 > "$work/debian-binary"

rm -f "$result"
printf '!<arch>\n' > "$result"
for part in debian-binary control.tar.xz data.tar.xz; do
	size=$(stat -c %s "$work/$part")
	printf '%-16s%-12s%-6s%-6s%-8s%-10s`\n' "$part" 0 0 0 100644 "$size" >> "$result"
	cat "$work/$part" >> "$result"
	# Every part starts at an even place.
	[ $((size % 2)) = 0 ] || printf '\n' >> "$result"
done
echo "Ready: $result"
