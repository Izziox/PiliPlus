#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."

bundle=build/linux/arm64/release/bundle
version=$(awk -F '"' '/^set\(FLUTTER_VERSION / { print $2 }' linux/flutter/ephemeral/generated_config.cmake)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]]
[[ -x $bundle/piliplus && -s $bundle/lib/libapp.so && -s $bundle/lib/libflutter_linux_gtk.so ]]
for binary in "$bundle/piliplus" "$bundle"/lib/*.so*; do
  readelf -h "$binary" | grep -E 'Machine: +AArch64$' >/dev/null || {
    echo "Not an ARM64 binary: $binary" >&2
    exit 1
  }
  # The build tree can satisfy a stale plugin RUNPATH even on a clean runner.
  if readelf -d "$binary" | grep -F "$PWD/" >&2; then
    echo "Build directory referenced by $binary" >&2
    exit 1
  fi
  # Check each file's own search path without helping it find bundled libraries.
  deps=$(env -u LD_LIBRARY_PATH ldd "$binary")
  # A runner with a JDK can resolve libjvm even though end users lack it.
  if grep -E '=> not found|libjvm\.so' <<< "$deps" >&2; then
    echo "Unsupported or missing dependency in $binary" >&2
    exit 1
  fi
done

mkdir -p dist
name="PiliPlus_linux_${version}_arm64"
staging=$(mktemp -d)
trap 'rm -r -- "$staging"' EXIT
root="$staging/package"
install -d "$root"/{DEBIAN,opt/PiliPlus,usr/bin}
cp -a "$bundle/." "$root/opt/PiliPlus/"
ln -s /opt/PiliPlus/piliplus "$root/usr/bin/piliplus"
install -Dm644 assets/linux/com.example.piliplus.desktop "$root/usr/share/applications/com.example.piliplus.desktop"
install -Dm644 assets/images/logo/logo.png "$root/usr/share/icons/hicolor/512x512/apps/piliplus.png"
size=$(du --apparent-size -kcs "$root/opt" "$root/usr" | awk 'END {print $1}')
sed -e 's/^Package: .*/Package: piliplus/' -e 's/^Architecture: .*/Architecture: arm64/' \
    -e "s/version_need_change/$version/" -e "s/size_need_change/$size/" \
    assets/linux/DEBIAN/control > "$root/DEBIAN/control"
(
  cd "$root"
  find opt usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums
)
dpkg-deb --build --root-owner-group "$root" "dist/$name.deb"
tar --owner=0 --group=0 --numeric-owner -czf "dist/$name.tar.gz" -C "$bundle" .
cd dist
sha256sum "$name.deb" "$name.tar.gz" > "$name.sha256"
sha256sum -c "$name.sha256"
