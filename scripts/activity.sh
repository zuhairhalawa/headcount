#!/bin/bash
# Daily activity for the sample well realm, from the author's own test
# wallets, so that the Headcount charts have real days to show. This is
# demo traffic and is labelled as such on the well's page and in the
# README. It never touches any realm other than the sample well.
#
#   scripts/activity.sh FUNDER_KEY
#
# FUNDER_KEY is a funded key in the default gnokey keybase. Test wallets
# live in their own keybase under .secrets/testers (never committed).
# Wallet n joins on day n-2 after the first run, up to 12 wallets, so
# the charts show new people arriving as well as people coming back.
#
# Environment: GNO_REMOTE, GNO_CHAINID, GNO_PASSWORD_FILE (as deploy.sh).
# GNO_PASSWORD_FILE is required here: it is also used for the testers.
set -euo pipefail

funder="${1:?usage: scripts/activity.sh FUNDER_KEY}"
remote="${GNO_REMOTE:-https://rpc.onyx.testnets.gno.land:443}"
chainid="${GNO_CHAINID:-onyx-1}"
pw="${GNO_PASSWORD_FILE:?set GNO_PASSWORD_FILE}"
here="$(cd "$(dirname "$0")/.." && pwd)"
ns="$(sed -n 's#^module = "gno.land/r/\(.*\)/well"#\1#p' "$here/r/well/gnomod.toml")"
well="gno.land/r/$ns/well"
home="$here/.secrets/testers"
mkdir -p "$home"
chmod 700 "$home"

today=$(( $(date -u +%s) / 86400 ))
[ -f "$home/start-day" ] || echo "$today" > "$home/start-day"
start=$(cat "$home/start-day")
wallets=$(( 3 + today - start ))
[ "$wallets" -gt 12 ] && wallets=12

addr_of() {
  gnokey list -home "$home" 2>/dev/null | sed -n "s/.*\. $1 (local) - addr: \(g1[0-9a-z]*\).*/\1/p"
}

# True only when the chain answers that the wallet holds nothing. If the
# question itself fails, the answer is "not known", and nothing is sent.
is_empty() {
  gnokey query "bank/balances/$1" -remote "$remote" 2>/dev/null | grep -x 'data: ""' >/dev/null
}

fund() {
  local out
  out="$(gnokey maketx send -to "$2" -send 3000000ugnot -gas-fee 3000ugnot -gas-wanted 3000000 \
    -chainid "$chainid" -remote "$remote" -insecure-password-stdin "$funder" < "$pw" 2>&1)" || true
  if printf '%s\n' "$out" | grep "^OK!" >/dev/null; then
    echo "$3 $1 $2 (funded 3 GNOT)"
  else
    echo "fail   funding $1:" >&2
    printf '%s\n' "$out" | grep -v "^Enter password" | sed 's/^/       /' >&2
    return 1
  fi
}

for i in $(seq 1 "$wallets"); do
  name="tester$i"
  addr="$(addr_of "$name")"
  if [ -z "$addr" ]; then
    # New wallet: the recovery phrase goes to a file, never to the screen.
    (cat "$pw"; cat "$pw") | gnokey add -home "$home" -insecure-password-stdin "$name" \
      > "$home/$name.mnemonic" 2>&1
    chmod 600 "$home/$name.mnemonic"
    addr="$(addr_of "$name")"
    fund "$name" "$addr" "new   " || continue
  elif is_empty "$addr"; then
    # A wallet made on a day the network was down was never funded:
    # fund it now instead of failing every day after.
    fund "$name" "$addr" "funded" || continue
  fi

  # Each wallet skips about one day in five, and peeks instead of
  # tossing about one day in three, on a fixed pattern.
  if [ $(( (today * 7 + i * 3) % 5 )) -eq 0 ]; then
    echo "rest   $name"
    continue
  fi
  fn=Toss
  [ $(( (today + i) % 3 )) -eq 0 ] && fn=Peek
  # Capture first, then look: piping gnokey straight into grep -q would
  # cut its output short and report a failure that did not happen.
  out="$(gnokey maketx call -home "$home" -pkgpath "$well" -func "$fn" \
    -gas-fee 20000ugnot -gas-wanted 20000000 -max-deposit 2000000ugnot \
    -chainid "$chainid" -remote "$remote" -insecure-password-stdin "$name" < "$pw" 2>&1)" || true
  if printf '%s\n' "$out" | grep "^OK!" >/dev/null; then
    echo "$(printf '%-6s' "$fn") $name ($(printf '%s\n' "$out" | sed -n 's/^STORAGE DELTA: *//p'))"
  else
    echo "fail   $name $fn:" >&2
    printf '%s\n' "$out" | grep -v "^Enter password" | sed 's/^/       /' >&2
  fi
done
