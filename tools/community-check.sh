#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Runs OmniWM Community's own package checker on the last commit, so a
# rejection shows before the push. Publishes nothing. Run with just
# check community; exits 1 when Community would skip a package.
#
# The checker, omniwm-catalog, is built from the OmniWM commit Community's
# workflow pins, once per commit, and kept in ~/Library/Caches/mullion.
# Needs the network, Xcode's Swift and jq.
#
# COMMUNITY_RAW and MULLION_CACHE override where Community's files are read
# and where the checker is kept, for the tests.
set -eu
cd "$(dirname "$0")/.."
raw=${COMMUNITY_RAW:-https://raw.githubusercontent.com/OmniNull/OmniWM-Community}
cache=${MULLION_CACHE:-$HOME/Library/Caches/mullion}/omniwm-catalog
work=$(mktemp -d -t mullion-community)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

fail() {
    echo "community-check: $1" >&2
    exit 1
}

curl -fsS "$raw/main/.github/workflows/catalog.yml" -o "$work/catalog.yml" || fail "cannot read Community's workflow"
curl -fsS "$raw/index/index.json" -o "$work/listed.json" || fail "cannot read Community's catalog"
setting() { sed -n "s/^  $1: *\"\([0-9a-z.]*\)\".*/\1/p" "$work/catalog.yml"; }
commit=$(setting OMNIWM_COMMIT)
floor=$(setting PROGRAMS_MIN_OMNIWM)
echo "$commit" | grep -qxE '[0-9a-f]{40}' || fail "no OmniWM commit in Community's workflow"

# OmniWM's Package.swift needs its frameworks and newest Swift; the checker
# needs only these targets.
build() {
    echo "community-check: building the checker from OmniWM $commit"
    src=$work/omniwm
    git init -q "$src"
    git -C "$src" remote add origin https://github.com/OmniNull/OmniWM.git
    git -C "$src" sparse-checkout set --no-cone /Sources/OmniWMLuau/ /Sources/OmniWMScriptHost/ \
        /Sources/OmniWMMetadata/ /Sources/OmniWMCatalog/ /Scripts/OmniWMCatalogTool/
    git -C "$src" fetch -q --depth 1 --filter=blob:none origin "$commit"
    git -C "$src" checkout -q FETCH_HEAD
    cat >"$src/Package.swift" <<'SWIFT'
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Catalog",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "omniwm-catalog", targets: ["OmniWMCatalogTool"])],
    targets: [
        .target(
            name: "OmniWMLuau",
            exclude: ["LICENSE.txt", "lua_LICENSE.txt", "VERSION", "Bytecode/src/BytecodeGraph.cpp"],
            cxxSettings: ["Common/include", "Ast/include", "Bytecode/include", "Compiler/include", "VM/include", "VM/src"]
                .map { .headerSearchPath($0) }
        ),
        .target(
            name: "OmniWMScriptHost",
            dependencies: ["OmniWMLuau"],
            cxxSettings: [
                .headerSearchPath("../OmniWMLuau/Ast/include"),
                .headerSearchPath("../OmniWMLuau/Common/include")
            ]
        ),
        .target(name: "OmniWMMetadata", dependencies: ["OmniWMScriptHost"]),
        .target(name: "OmniWMCatalog"),
        .executableTarget(
            name: "OmniWMCatalogTool",
            dependencies: ["OmniWMCatalog", "OmniWMMetadata"],
            path: "Scripts/OmniWMCatalogTool"
        )
    ],
    cxxLanguageStandard: .cxx17
)
SWIFT
    # Checking a local folder leaves out the public catalog's rules (licence,
    # Luau compilation) that Community applies; turn them on.
    builder=$src/Scripts/OmniWMCatalogTool/CatalogBuilder.swift
    sed -i '' 's/build(from: source, programsFloor: programsFloor)/build(from: source, programsFloor: programsFloor, publicCatalog: true)/' "$builder"
    grep -q 'publicCatalog: true' "$builder" || fail "OmniWM's checker changed; update tools/community-check.sh"
    swift build -c release --package-path "$src" --product omniwm-catalog >"$work/build.log" 2>&1 || {
        tail -n 30 "$work/build.log" >&2
        fail "the checker did not build"
    }
    mkdir -p "$cache"
    cp "$src/.build/release/omniwm-catalog" "$cache/.$commit.$$"
    mv "$cache/.$commit.$$" "$cache/$commit"
}
[ -x "$cache/$commit" ] || build

[ -z "$(git status --porcelain)" ] || echo "community-check: uncommitted changes are not checked"
mkdir "$work/repo"
git archive --format=tar -o "$work/repo.tar" HEAD
tar -xf "$work/repo.tar" -C "$work/repo"
echo "return { { dir = \"$work/repo\", id = \"olujicz/omniwm-mullion\" } }" >"$work/sources.luau"
set -- --sources "$work/sources.luau" --out "$work/out"
[ -z "$floor" ] || set -- "$@" --programs-min-omniwm "$floor"
"$cache/$commit" "$@" >"$work/run.log" 2>&1 || {
    cat "$work/run.log" >&2
    fail "the checker failed"
}

jq -r --slurpfile listed "$work/listed.json" '
    ($listed[0].packages | map({key: .id, value: .version}) | from_entries) as $now
    | (.packages[] | "accepted: \(.id) \(.version) (" + (
        if $now[.id] == null then "not listed yet"
        elif $now[.id] == .version then "already listed, so a push publishes nothing new"
        else "Community lists \($now[.id])" end) + ")"),
      (.skipped[] | "REJECTED: \(.source): \(.reason)")' "$work/out/index.json"
jq -e '(.packages | length > 0) and (.skipped | length == 0)' "$work/out/index.json" >/dev/null \
    || fail "Community would not list everything in $(git rev-parse --short HEAD)"
echo "community-check: ok ($(git rev-parse --short HEAD))"
