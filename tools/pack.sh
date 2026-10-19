#!/usr/bin/env bash
# Builds the installable zip:  tools/pack.sh <out-dir>
#
# One packer for the release job and the test job, so the archive the suite
# checks is the archive that ships.
#
# What goes in: the manifest, the card, the credits, EVERY top-level .lua, and
# assets/.  The .lua files are a glob on purpose.  0.37.1 named its files by
# hand, main.lua and nothing else, and so shipped without gen3.lua: on
# FireRed, LeafGreen and Emerald main.lua hands the boot to gen3.lua by
# mod:read, found nothing, and the mod did nothing -- no backdrops and no
# BACKDROPS row.  A new runtime file at the root is now packed without anyone
# remembering to list it.
#
# Then the archive is checked rather than trusted: the manifest at the root
# (where LauncherMods.locateRoot looks), every file the code reads by name
# present in it, and every packed .lua compiling.

set -euo pipefail

out="${1:?usage: tools/pack.sh <out-dir>}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
cd "$(dirname "$0")/.."

version="$(python3 -c "import json; print(json.load(open('manifest.json'))['version'])")"
staging="$(mktemp -d)"
building="$(mktemp -d)"
trap 'rm -rf "$staging" "$building"' EXIT

cp manifest.json mod.card CREDITS.md ./*.lua "$staging/"
cp -R assets "$staging/assets"

# Built beside the staging copy and moved into place only once every check
# below has passed, so a refused archive never sits in the output folder
# looking like a release.
zip_name="gen1arena-${version}.zip"
zip_path="$building/$zip_name"
(cd "$staging" && zip -qr "$zip_path" .)

# The code reads its own files by name (main.lua: self:read("gen3.lua")), and
# a name that is not in the archive is a feature that silently is not there.
python3 - "$zip_path" "$version" "$staging" <<'PY'
import json, os, re, sys, zipfile

zip_path, version, staging = sys.argv[1], sys.argv[2], sys.argv[3]
archive = zipfile.ZipFile(zip_path)
names = set(archive.namelist())
problems = []

if "manifest.json" not in names:
    problems.append("manifest.json is not at the archive root")
else:
    manifest = json.loads(archive.read("manifest.json"))
    if manifest.get("version") != version:
        problems.append(f"packed manifest says {manifest.get('version')}, expected {version}")
    if not manifest.get("github"):
        problems.append("packed manifest has no github field, so the game cannot offer updates for it")
    entry = manifest.get("entry", "main.lua")
    if entry not in names:
        problems.append(f"the manifest's entry {entry} is not in the archive")

for name in sorted(os.listdir(staging)):
    if not name.endswith(".lua"):
        continue
    with open(os.path.join(staging, name), encoding="utf-8") as fh:
        text = fh.read()
    # Either quote.  Only a name with an extension: a file's own
    # handle:read("*a") or read("l") is a format, not a file in the mod.
    for target in re.findall(r':read\(\s*["\']([^"\'*]+\.[A-Za-z0-9]+)["\']\s*\)', text):
        if target not in names:
            problems.append(f"{name} reads {target}, which is not in the archive")

if problems:
    for p in problems:
        print(f"::error::{p}")
    raise SystemExit(1)
print(f"manifest at the root at {version}, every file the code reads is packed")
PY

# Every packed .lua compiles.  luac5.4 where the release job installs it,
# LuaJIT where the test job does; the code is written to both.
for lua in "$staging"/*.lua; do
  if command -v luac5.4 >/dev/null 2>&1; then
    luac5.4 -p "$lua"
  elif command -v luajit >/dev/null 2>&1; then
    luajit -b "$lua" /dev/null
  else
    echo "::error::no luac5.4 or luajit to check $(basename "$lua") with"
    exit 1
  fi
  echo "$(basename "$lua") parses"
done

unzip -l "$zip_path" | tail -1
mv "$zip_path" "$out/$zip_name"
echo "$out/$zip_name"
