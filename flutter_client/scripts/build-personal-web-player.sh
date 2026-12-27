#!/bin/bash
# Build the pinned upstream player with its supported single-reader option.
# This keeps the GPU proxy's per-playback connection available to both tracks.
set -euo pipefail

project_dir=$(cd "$(dirname "$0")/.." && pwd)
output_dir="${1:-$project_dir/build/web-player-assets}"
mkdir -p "$output_dir"
output_dir=$(cd "$output_dir" && pwd)
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/m3u-web-player.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT

version=0.3.0
source_commit=677f28397810b9ba48a795b0bc30537d98ace324
name="m3ue-web-$version-single-reader.1"
git clone --quiet --depth 1 --branch "v$version" \
  https://github.com/m3ue/m3u-web.git "$build_dir/source"
cd "$build_dir/source"
test "$(git rev-parse HEAD)" = "$source_commit"
git apply --check "$project_dir/scripts/patches/m3u-web-single-reader.patch"
git apply "$project_dir/scripts/patches/m3u-web-single-reader.patch"
npm ci --no-audit --no-fund
npm run typecheck
npm test
npm run build

# Ship the modified preferred source form as well as the bundled licenses.
mkdir -p dist/patches
cp src/mediabunny/mkv-player.ts dist/patches/mkv-player.ts
cat > PERSONAL-PATCH.md <<EOF
Based on @m3ue/web $version, commit $source_commit, licensed under MPL-2.0.
The only player change sets Mediabunny UrlSource.parallelism to 1 so a
connection-limited IPTV proxy cannot cancel another track's range read.
The modified source is provided in dist/patches/mkv-player.ts and the full
source archive distributed beside this package. Bundled dependency licenses
remain in dist/licenses. scripts/patches/m3u-web-single-reader.patch in the
personal M3U TV repository records the change.
EOF
cp PERSONAL-PATCH.md dist/PERSONAL-PATCH.md
npm pack --ignore-scripts --pack-destination "$output_dir"
mv "$output_dir/m3ue-web-$version.tgz" "$output_dir/$name.tgz"
tar --exclude=.git --exclude=node_modules --exclude=dist \
  -czf "$output_dir/$name-source.tar.gz" .
cd "$output_dir"
shasum -a 256 "$name.tgz" "$name-source.tar.gz" > "$name.sha256"
printf 'Built %s with modified source and licenses.\n' "$name"
