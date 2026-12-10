#!/bin/bash
# Runs Headcount on a local chain with a made-up history, to look at the
# pages. It works on a copy of the code, so the seeding function below
# never becomes part of the real realm.
#
#   dev/local.sh            start gnodev on :8899 (web) and :26699 (rpc)
#   dev/local.sh seed KEY   fill it with sample data, signing with gnokey KEY
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$PATH:$HOME/.gno/bin"
: "${GNOROOT:?set GNOROOT to a checkout of gnolang/gno at tag v1.8.0}"
ns="$(sed -n 's#^module = "gno.land/r/\(.*\)/headcount"#\1#p' "$here/r/headcount/gnomod.toml")"

if [ "${1:-}" = "seed" ]; then
  gnokey maketx call -pkgpath "gno.land/r/$ns/headcount" -func SeedDev \
    -gas-fee 3000000ugnot -gas-wanted 2900000000 -max-deposit 900000000ugnot \
    -chainid dev -remote 127.0.0.1:26699 ${3:-} "$2"
  exit
fi

work="$(mktemp -d)"
cp -R "$here/p" "$here/r" "$here/gnowork.toml" "$work/"
cp "$here/dev/seed_dev.gno.txt" "$work/r/headcount/seed_dev.gno"
cd "$work"
exec gnodev local -no-watch -web-listener 127.0.0.1:8899 -node-rpc-listener 127.0.0.1:26699 \
  ./p/dots ./r/headcount ./r/headcount/board ./r/headcount/badge ./r/well
