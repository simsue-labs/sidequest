#!/usr/bin/env bash
# Seed GnoBounty on Onyx: one bounty awarded, one cancelled, one still open.
set -uo pipefail
cd /workspace/work/gnome_tavern
GNOKEY=./bin/gnokey
KEYS=$PWD/keys
P=${P:-gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/bounty}
REMOTE=${REMOTE:-https://rpc.onyx.testnets.gno.land:443}
CHAINID=${CHAINID:-onyx-1}
DPASS='demo-pass-2026'
A=g198gf7ug9saujpduka8av5wr472julqtl8klwyy   # alice
B=g1ypm5jf6zfdym0r3xh0s470vpf5a65kk9hcnnxn   # bob
C=g12enmu9s3a0kzxlutjm4ucx8v9dj908rfhz9gvl   # carol
D=g1tmaxxdxksmvz99apgu48zkc7q4l0nt87nfte9t   # dave

call() { # call <key> <func> [args...] ; SEND env attaches ugnot
  local key=$1 fn=$2; shift 2
  local args=()
  for x in "$@"; do args+=(-args "$x"); done
  local send=()
  [ -n "${SEND:-}" ] && send=(-send "$SEND")
  printf '%s\n' "$DPASS" | timeout 200 "$GNOKEY" maketx call --home "$KEYS" --insecure-password-stdin \
    -pkgpath "$P" -func "$fn" "${args[@]}" "${send[@]}" \
    -gas-fee 1000000ugnot -gas-wanted 30000000 -broadcast -chainid "$CHAINID" -remote "$REMOTE" "$key" 2>&1 \
    | grep -E "OK!|Error|Data:|GAS USED" | head -3
  sleep 4
}

echo "== bounty 1: alice posts 2 GNOT, carol reviews; bob claims; carol awards"
SEND=2000000ugnot call alice Post "Add a dark-mode stylesheet to the demo page" "One stylesheet, no layout change, must keep the print view readable." "$C"
call bob ClaimBounty 1 "9f2c1d3a7b6e5f40aa1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f6071" "Shipped in branch darkmode; preview link in the note."
call carol Award 1 1 "Looks right in both themes."

echo "== bounty 2: dave posts 3 GNOT, alice reviews, then dave cancels"
SEND=3000000ugnot call dave Post "Write table-driven tests for the amount formatter" "Cover 0, 1, 999, 1 GNOT, 12.5 GNOT, and a negative value. No new dependencies." "$A"
call dave Cancel 2 "Scope changed; refunded the poster."

echo "== bounty 3: bob posts 1.5 GNOT, dave reviews; alice claims; left open"
SEND=1500000ugnot call bob Post "Draw a one-colour logo for the realm" "SVG, square, works on light and dark. Attach the hash of the SVG." "$D"
call alice ClaimBounty 3 "3c9e0b7a5d1f2e4c6a8b0d2f4e6a8c0e2b4d6f8a0c2e4b6d8f0a2c4e6b8d0f2a" "First pass attached; happy to redraw if you want it rounder."

echo "== state"
timeout 60 "$GNOKEY" query vm/qrender -remote "$REMOTE" -data "$P:" 2>&1 | sed -n 's/^data: //p'
