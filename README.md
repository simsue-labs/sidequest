# Sidequest — a bounty board where the reward is already on the chain

[![gno test](https://github.com/simsue-labs/sidequest/actions/workflows/test.yml/badge.svg)](https://github.com/simsue-labs/sidequest/actions/workflows/test.yml)


Anyone posts a bounty by attaching the GNOT to the call. Anyone claims it with a
short note and a sha256 of what they delivered. The poster — or the reviewer
named when the bounty was posted — accepts one claim, and that acceptance pays
the worker **in the same transaction**. There is no pot that survives a bounty:
a closed bounty has already paid the worker or refunded the poster.

Built for **Gnome Tavern** (Gno.land hackathon). MIT. The name avoids the reserved "Gno" prefix the hackathon rules forbid.

## Live on the Onyx testnet

| what | where |
| --- | --- |
| realm | `gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/sidequest` |
| web | https://onyx.testnets.gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/sidequest |
| bounty page | https://onyx.testnets.gno.land/r/g1clg66ctg04upf7tpaww5nmt0ymmuq0evm095h8/sidequest:bounty/3 |
| deploy tx | height **1,784,192**, 16,905,265 gas, chain `onyx-1` |
| package status | `vm/qpkgmeta_json` → **`live`** (GPAS verdict: *passed* (live)) |

Three bounties were run on the live realm with the demo keys
(`scripts/seed.sh`), covering all three ways a bounty can end while one stays
open for a visitor to try:

| id | reward | how it ended |
| --- | --- | --- |
| 1 | 1.50 GNOT | bob posted, alice claimed, still **open** — dave can award or bob can cancel |
| 2 | 2.00 GNOT | alice posted, bob claimed, carol (the named reviewer) awarded → bob paid |
| 3 | 3.00 GNOT | dave posted, then cancelled before any claim → 3.00 GNOT back to dave |

`vm/qrender` on the live realm returns exactly that board:

```
| id | reward (GNOT) | state | claims | poster | title |
| 1 | 1.50 | open | 1 | g1ypm5jf...nnxn | Draw a one-colour logo for the realm |
| 2 | 2.00 | awarded | 1 | g198gf7u...lwyy | Add a dark-mode stylesheet to the sidequest page |
| 3 | 3.00 | cancelled | 0 | g1tmaxxd...te9t | Write table-driven tests for the amount formatter |
```

### Onyx parks new packages as inert

Onyx runs with `vm:p:code_submission_policy = "inert"`: `addpkg` answers `OK!`
and `success:true` at once, but the package is parked until an automatic
approver type-checks it. `vm/qpkgmeta_json` tells you which state it is in
(`inert` / `live`), and https://gpas.onyx.testnets.gno.land lists the verdict.
This realm came back `passed` about ninety seconds after the deploy.

Also note the RPC: `rpc.latest.testnets.gno.land` flapped while this was
deployed, and `gnokey` failed with `context deadline exceeded` on HTTP/2 while a
plain HTTP/1.1 request to `rpc.onyx.testnets.gno.land` worked. Retrying the same
broadcast against the working endpoint succeeded; nothing had been sent before
that, which `vm/qpkgmeta_json` (`absent`) confirmed.

## The calls

| call | who | what happens |
| --- | --- | --- |
| `Post(title, memo, reviewer)` + attached ugnot | anyone | opens a bounty and locks the reward; returns its id |
| `ClaimBounty(id, sha256, note)` | anyone but the poster | records what was delivered; no money moves |
| `Award(id, claimIndex, note)` | poster, or the reviewer named at posting | pays that claim's worker, state `awarded` |
| `Cancel(id, reason)` | poster while no claim is awarded; reviewer any time | refunds the poster, state `cancelled` |

`Render("/")` is the board above; `Render("bounty/<id>")` is one bounty with its
claims and the next call each side can make. Every entry point calls
`assertUserCall(cur)`, so an intermediary realm cannot act with its own identity.

## Why the rules are testable

| rule | test |
| --- | --- |
| posting locks exactly the attached reward and records the reviewer | `TestPostLocksTheReward` |
| a claim pays nothing, and awarding pays the claim's own worker | `TestClaimThenAwardPaysTheWorker` |
| the named reviewer can award even though the poster did not | `TestNamedReviewerAwards` |
| cancelling refunds the poster in full | `TestCancelRefundsThePoster` |
| poster cannot claim their own bounty, a stranger cannot award, a cancelled bounty pays nobody, a claim index out of range panics, and the reward cannot be awarded twice | `TestRulesRefuse` |
| the board and one bounty render their actual on-chain state | `TestRenderShowsBoardAndBounty` |

```
$ gno test .
ok  	.	1.61s
$ gno lint .     # no output
```

Only standard imports (`chain`, `chain/banker`, `chain/runtime/unsafe`,
`strconv`, `strings`, `time`) — nothing the Onyx release does not ship.

## Deploy it yourself

```
GNOKEY_PASS=… GNOKEY=/path/to/gnokey GNOKEY_HOME=~/.config/gno \
  REMOTE=https://rpc.onyx.testnets.gno.land:443 ./scripts/deploy.sh
# then: gnokey query vm/qpkgmeta_json -remote $REMOTE -data "$PKGPATH"
```

`scripts/seed.sh` runs the three bounties above against a deployed realm.

## Layout

```
bounty.gno        state, entry points, and the invariants each one enforces
render.gno        the board, one bounty page, amount formatting, short addresses
bounty_test.gno   the six tests listed above
gnomod.toml       module gno.land/r/simsue/sidequest
scripts/          deploy.sh, seed.sh
index.html        the landing page for GitHub Pages
docs/             demo clip built from the live realm's own output
```
