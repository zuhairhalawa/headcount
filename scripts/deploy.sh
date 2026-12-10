#!/bin/bash
# Deploys Headcount to a gno.land network: the dots package, the
# headcount realm, its board, its badge, and the sample well realm, in
# that order.
# Each package must be live before the next one is sent, because on
# Onyx a new package waits for the package-approvals oracle (gpao).
#
#   scripts/deploy.sh KEY [NAMESPACE]
#
#   KEY        a key in your gnokey keybase, funded on the target chain
#   NAMESPACE  where to deploy (default: nym-headcount001). Use your own
#              g1... address, or a nym-... name registered to KEY.
#
# Environment:
#   GNO_REMOTE           RPC (default https://rpc.onyx.testnets.gno.land:443)
#   GNO_CHAINID          chain ID (default onyx-1)
#   GNO_PASSWORD_FILE    file with KEY's password, for unattended runs;
#                        without it gnokey asks for the password
#
# A package that is already live at its path is skipped, so the script
# can be run again after a failure.
set -euo pipefail

key="${1:?usage: scripts/deploy.sh KEY [NAMESPACE]}"
ns="${2:-nym-headcount001}"
remote="${GNO_REMOTE:-https://rpc.onyx.testnets.gno.land:443}"
chainid="${GNO_CHAINID:-onyx-1}"
here="$(cd "$(dirname "$0")/.." && pwd)"

command -v gnokey >/dev/null || { echo "gnokey not found: see README, Setup" >&2; exit 1; }

# Work on a copy, with the namespace replaced if it is not ours. Test
# files are deployed too, as is usual on gno.land: they are part of the
# source a reader can check.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -R "$here/p" "$here/r" "$work/"
if [ "$ns" != "nym-headcount001" ]; then
  grep -rl "nym-headcount001" "$work" | while read -r f; do
    sed -i.bak "s#nym-headcount001#$ns#g" "$f" && rm -f "$f.bak"
  done
fi

sign() {
  if [ -n "${GNO_PASSWORD_FILE:-}" ]; then
    gnokey "$@" -insecure-password-stdin "$key" < "$GNO_PASSWORD_FILE"
  else
    gnokey "$@" "$key"
  fi
}

status() {
  gnokey query vm/qpkgmeta_json -data "$1" -remote "$remote" 2>/dev/null |
    sed -n 's/.*"status":"\([a-z]*\)".*/\1/p' || true
}

deploy() {
  local dir="$1" path="$2"
  local now
  now="$(status "$path")"
  if [ "$now" = "live" ]; then
    echo "skip   $path (already live)"
    return
  fi
  if [ "$now" != "absent" ] && [ -n "$now" ]; then
    echo "wait   $path is '$now', not sending it again" >&2
  else
    # Measure the gas first, then send with the suggested amount.
    local sim est
    sim="$(sign maketx addpkg -pkgpath "$path" -pkgdir "$work/$dir" \
      -gas-fee 1000000ugnot -gas-wanted 900000000 -max-deposit 50000000ugnot \
      -chainid "$chainid" -remote "$remote" -simulate only 2>&1)" || true
    est="$(printf '%s\n' "$sim" | sed -n 's/.*with 5% margin: \([0-9]*\).*/\1/p')"
    if [ -z "$est" ]; then
      echo "fail   $path: the simulation did not pass:" >&2
      printf '%s\n' "$sim" | sed 's/^/       /' >&2
      exit 1
    fi
    echo "send   $path (gas $est)"
    local out
    out="$(sign maketx addpkg -pkgpath "$path" -pkgdir "$work/$dir" \
      -gas-fee "$((est / 1000 + 1))ugnot" -gas-wanted "$est" -max-deposit 50000000ugnot \
      -chainid "$chainid" -remote "$remote" 2>&1)" || true
    if ! printf '%s\n' "$out" | grep "^OK!" >/dev/null; then
      echo "fail   $path: the transaction was not accepted:" >&2
      printf '%s\n' "$out" | sed 's/^/       /' >&2
      exit 1
    fi
    printf '%s\n' "$out" | grep -E "TX HASH|STORAGE FEE" | sed 's/^/       /'
  fi
  # Wait for approval: up to 30 minutes.
  for _ in $(seq 1 180); do
    [ "$(status "$path")" = "live" ] && { echo "live   $path"; return; }
    sleep 10
  done
  echo "wait   $path is still not live after 30 minutes." >&2
  echo "       Check https://gpas.onyx.testnets.gno.land and run this script again later." >&2
  exit 1
}

deploy p/dots            "gno.land/p/$ns/dots"
deploy r/headcount       "gno.land/r/$ns/headcount"
deploy r/headcount/board "gno.land/r/$ns/headcount/board"
deploy r/headcount/badge "gno.land/r/$ns/headcount/badge"
deploy r/well            "gno.land/r/$ns/well"

web="${remote/rpc./}"; web="${web%:443}"
echo
echo "Done. Open $web/r/$ns/headcount/board"
