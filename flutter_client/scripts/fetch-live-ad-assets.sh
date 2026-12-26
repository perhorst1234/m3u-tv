#!/bin/bash
# Fetch the pinned local runtime and package the upstream AdHush source unchanged.
set -euo pipefail
cd "$(dirname "$0")/.."

pyodide_version=314.0.8
adhush_version=0.28.5
numpy_wheel=numpy-2.4.6-cp314-cp314-pyemscripten_2026_0_wasm32.whl
destination=web/js/live-ad
stamp="$pyodide_version $adhush_version $numpy_wheel"

if [ -f "$destination/.versions" ] && [ "$(cat "$destination/.versions")" = "$stamp" ] &&
  [ -s "$destination/adhush.zip" ] && [ -s "$destination/pyodide.asm.wasm" ] &&
  [ -s "$destination/$numpy_wheel" ]; then
  exit 0
fi

stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
download() {
  curl --fail --location --silent --show-error --retry 2 --connect-timeout 8 \
    --max-time 60 "$1" --output "$2"
  printf '%s  %s\n' "$3" "$2" | shasum -a 256 --check --status
}

download "https://github.com/pyodide/pyodide/releases/download/$pyodide_version/pyodide-core-$pyodide_version.tar.bz2" \
  "$stage/pyodide.tar.bz2" ff3e5f9d9bc8e98ff30b99515535fc24d375994f47a978c61975d653e162ca37
download "https://codeload.github.com/socrtwo/adhush/tar.gz/refs/tags/v$adhush_version" \
  "$stage/adhush.tar.gz" f0ce8cfdf7ac9207cf1239980884b925cdec543c3f03f0ce2978ce68e477554a
mkdir -p "$stage/runtime"
download "https://cdn.jsdelivr.net/pyodide/v$pyodide_version/full/$numpy_wheel" \
  "$stage/runtime/$numpy_wheel" a292c1f5d7d8a2208cd5e94fc467604c131cabcd2fc14fed6eefde121e7fabdf

python3 - "$stage" "$adhush_version" <<'PY'
from pathlib import Path
import sys
import tarfile
import zipfile

stage = Path(sys.argv[1])
runtime = stage / 'runtime'
with tarfile.open(stage / 'pyodide.tar.bz2') as source:
    for name in ('pyodide.mjs', 'pyodide.asm.mjs', 'pyodide.asm.wasm',
                 'pyodide-lock.json', 'python_stdlib.zip'):
        (runtime / name).write_bytes(source.extractfile(f'pyodide/{name}').read())

base = f'adhush-{sys.argv[2]}/'
with tarfile.open(stage / 'adhush.tar.gz') as source:
    (runtime / 'adhush-LICENSE.txt').write_bytes(source.extractfile(base + 'LICENSE').read())
    with zipfile.ZipFile(runtime / 'adhush.zip', 'w', compression=zipfile.ZIP_DEFLATED) as package:
        for member in source:
            if member.isfile() and member.name.startswith(base + 'src/adhush/'):
                name = member.name.removeprefix(base + 'src/')
                package.writestr(name, source.extractfile(member).read())
PY

curl --fail --location --silent --show-error --retry 2 --connect-timeout 8 \
  --max-time 20 "https://raw.githubusercontent.com/pyodide/pyodide/$pyodide_version/LICENSE" \
  --output "$stage/runtime/pyodide-LICENSE.txt"

mkdir -p "$destination"
cp "$stage/runtime/"* "$destination/"
printf '%s\n' "$stamp" > "$destination/.versions"
