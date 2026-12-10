# Headcount

**How many real people use a realm, counted on chain.**

A realm adds one line. Headcount counts the people who use it, and nobody can edit the result: the realm is named by the Gno VM, and the person is the wallet that signed the transaction.

| | |
|---|---|
| **The board** (start here) | https://onyx.testnets.gno.land/r/nym-headcount001/headcount/board |
| Counting realm | [`gno.land/r/nym-headcount001/headcount`](https://onyx.testnets.gno.land/r/nym-headcount001/headcount) |
| Badge for your own page | [`gno.land/r/nym-headcount001/headcount/badge`](https://onyx.testnets.gno.land/r/nym-headcount001/headcount/badge) |
| Chart package | [`gno.land/p/nym-headcount001/dots`](https://onyx.testnets.gno.land/p/nym-headcount001/dots) |
| Sample realm to try it | [`gno.land/r/nym-headcount001/well`](https://onyx.testnets.gno.land/r/nym-headcount001/well) |
| Network | Gno.land Onyx testnet, chain ID `onyx-1` |
| Demo video | [youtu.be/RrCNr2fXJ4A](https://youtu.be/RrCNr2fXJ4A) (1 min 15 s) |

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/realm-page-dark.png">
  <img alt="The board page of a realm: one dot per person, red for people who came back on another day, and one column of dots per day" src="docs/media/realm-page.png">
</picture>

## Why

Every app says it has users. On gno.land nobody can check that number today, and the Gnome Tavern retention prize asks for exactly this kind of number: unique addresses, transactions, monthly active addresses, and it does not count wallets made only to press a button.

A realm cannot report its own usage honestly even if it wants to, because the reader has no reason to trust a number the realm wrote itself. Headcount keeps the count in a separate realm that has no owner, and takes both facts it needs from the VM instead of from arguments.

## Use it

```go
import "gno.land/r/nym-headcount001/headcount"

func Play(cur realm) {
	headcount.Hit(cross(cur))
	// your code
}
```

That is all. The next call to `Play` puts your realm on [the board](https://onyx.testnets.gno.land/r/nym-headcount001/headcount/board).

To see which functions people use, give the call a label:

```go
headcount.Tag(cross(cur), "play")
```

Labels are 1 to 24 characters of `a-z`, `0-9`, `-` and `_`, at most 12 per realm.

## See it count you

![A new wallet tosses a coin in the sample well, and the board goes from 5 people to 6](docs/media/count-yourself.gif)

A brand-new wallet tosses a coin in the sample well, and the board goes from 5 people to 6. This was recorded on the live Onyx testnet: the pages, the command and its output are real. To try it yourself, open [the well](https://onyx.testnets.gno.land/r/nym-headcount001/well) and press **Toss a coin**.

## What you see

The board draws every page inside gnoweb. There is no website to host and nothing to install.

![The board's front page: every counted realm with its people, people who came back, active people, calls and a 30-day strip](docs/media/board.png)

- **All realms**: people, people who came back, active people in the last 30 days, calls, and a 30-day strip for each realm.
- **One realm**: one dot per person. A solid red dot is someone who came back on another day; a ring is someone who came once; a dot with a centre mark was here today. Below it, one column of dots per day for the last 30 days. Above 160 people, one dot stands for a round number of people, and the chart says so.
- **The numbers**, each with the exact function call that returns it, so anyone can check the page against the chain.
- **People**: every counted wallet, with first and last day, days and calls, 50 per page.
- **Targets**: put goals in the address and see how far you are, for example [`?users=50&calls=500&active=20`](https://onyx.testnets.gno.land/r/nym-headcount001/headcount/board:r/nym-headcount001/well?users=50&calls=500&active=20).

![The numbers table of a realm page: each number next to the function call that returns it](docs/media/numbers.png)

The charts come from `dots`, a small package for unit charts that any realm can import. Every mark stands for one thing or a stated round number of things, so a reader can count what the chart claims. The colours are chosen to read on both the light and the dark gnoweb theme, because an SVG shown as an image cannot see the page's theme.

## How it counts, and why you can trust it

| Fact | Where it comes from |
|---|---|
| Which realm is counted | `cur.Previous()` inside `Hit`: the realm that made the call, as the VM saw it. A realm cannot report for another realm. |
| Which person is counted | The user at the top of the same call chain: the wallet that signed the transaction. A realm cannot report a user who did not sign. |
| Which day | Block time, in UTC days. |

- A wallet that calls `Hit` directly is refused: there is no realm to count it for.
- Only realms under `/r/` are counted, not packages or run scripts.
- Headcount has no owner, no admin function and no upgrade path. It holds no coins and charges no fee.
- Headcount never makes the calling realm's transaction fail because of counting. If something is out of range, it stops counting and emits an event; the caller's call goes on.

**What it cannot tell you.** One person can own many wallets. Headcount counts wallets that signed, and shows how many came back on another day. That makes cheap one-click padding visible, but a patient person with many wallets can still come back with each of them.

## Read the numbers from your own realm

Every reading function is plain and returns values or fresh copies, never pointers into Headcount's state. Anyone can also call them with `gnokey query vm/qeval`.

| Function | Returns |
|---|---|
| `Users(path)` | distinct people |
| `Returning(path)` | people who called on two or more different days |
| `Active(path, days)` | people with a call in the last `days` days, today included. Exact. |
| `Calls(path)` | counted calls |
| `Seen(path, addr)` | whether a wallet has ever called the realm |
| `Visitor(path, addr)` | first day, last day, days, calls of one wallet |
| `Day(path, day)` | calls, active people and new people on one UTC day |
| `FirstDay(path)`, `Today()` | days since 1970-01-01, UTC |
| `Labels(path)`, `LabelCalls(path, label)` | the labels used with `Tag`, and their calls |
| `People(path, offset, limit)`, `Paths(offset, limit)` | lists, paged |

For example, a realm can let only people who have played a round of dice into its tournament:

```go
if !headcount.Seen("gno.land/r/alice/dice", user) {
	panic("play a round of dice first")
}
```

## Show your numbers on your own page

One more line, in `Render`, puts a badge on the realm's own page: one dot per person, red for the people who came back on another day. It is read from Headcount every time the page is drawn, and it links to the realm's page on the board, where every number can be checked.

```go
import "gno.land/r/nym-headcount001/headcount/badge"

func Render(path string) string {
	return "# Dice\n\n" + badge.For("gno.land/r/alice/dice") + "\n"
}
```

<img width="493" alt="The badge of the sample well: one dot per person, red for people who came back, with the totals next to the dots" src="docs/media/badge.png">

Above twenty people one dot stands for a round number of people, and the badge says how many. To see the badge of any counted realm, open [the badge realm](https://onyx.testnets.gno.land/r/nym-headcount001/headcount/badge:r/nym-headcount001/well) with its path. Like the board, the badge keeps no state and only reads.

## What it costs

Measured on gno v1.8.0 and on the Onyx testnet. Storage deposit is 100 ugnot per byte.

| | Cost |
|---|---|
| Gas added to a counted call | about 5 million gas, about 0.005 GNOT at the current minimum gas price |
| Storage for a new person | one 56-byte record: about 0.006 GNOT of storage deposit |
| The first person in each of the 32 shards | also pays for the shard, about 760 bytes (about 0.08 GNOT) once, so a realm's first few dozen people cost a little more |
| A realm's first counted call | its meter, about 7 kB (about 0.7 GNOT), once |
| Later calls by the same person | update the record in place |

The first version of Headcount kept people and days in trees and added about 8.5 million gas to every call. The current layout was built from measurements so that a counted call loads three stored objects and saves two:

```
dir[64]           realm path -> meter, in 64 small maps
meter             totals, today's counters, labels
meter.shards[32]  people, as sorted fixed-width text, one shard per first address character
meter.past        one fixed-width record per past day, found by position
```

Rolling windows such as "active in the last 30 days" are exact without storing a set of people per day. Each person "rests" on the last day they were seen, so the people active in any window of days is the sum of those days' resting counts. The tests check this and the other invariants after mixed histories.

## The packages

| Path | What it is |
|---|---|
| `r/nym-headcount001/headcount` | the counting realm. Kept small on purpose, because it holds the counts and cannot be changed. |
| `r/nym-headcount001/headcount/board` | the pages and charts. It only reads, through the same public functions any realm can call, so it can be replaced without losing a count. |
| `r/nym-headcount001/headcount/badge` | the badge a realm shows on its own page with `badge.For`. It only reads, like the board. |
| `p/nym-headcount001/dots` | unit charts for gnoweb: `Grid`, `Columns`, `Strip`, `Image`. No state, standard library only. |
| `r/nym-headcount001/well` | a wishing well: the smallest real use of Headcount. |

## Setup from a clean clone

You need macOS or Linux, `git`, `curl` and `bash`.

1. Install the gno tools, version v1.8.0 (the version the Onyx testnet runs). The official release has prebuilt binaries; check them against `CHECKSUMS.txt` in the same release.

   ```bash
   mkdir -p ~/.gno/bin && cd ~/.gno/bin
   for b in gno gnokey gnodev; do curl -fsSLo $b "https://github.com/gnolang/gno/releases/download/v1.8.0/${b}_darwin_arm64"; chmod +x $b; done
   export PATH="$PATH:$HOME/.gno/bin"
   ```

   On Linux or an Intel Mac, replace `darwin_arm64` with `linux_amd64`, `linux_arm64` or `darwin_amd64`.

2. The `gno` tool reads the standard library from a source checkout of the same version:

   ```bash
   git clone --depth 1 --branch v1.8.0 https://github.com/gnolang/gno.git ~/gno-v1.8.0
   export GNOROOT=$HOME/gno-v1.8.0
   ```

3. Run the tests:

   ```bash
   gno test ./p/... ./r/...
   ```

   56 tests: unit tests, call-chain tests through real realms, and page tests that count a realm and check every board page and its badge on the realm's own page.

4. Run it on a local chain with a made-up history, then open http://127.0.0.1:8899/r/nym-headcount001/headcount/board:

   ```bash
   dev/local.sh
   ```

   In a second terminal, fill it with sample data (any key in your gnokey keybase works; gnodev funds it):

   ```bash
   dev/local.sh seed YOUR_KEY
   ```

5. Deploy to the testnet under your own namespace. Create a key with `gnokey add YOUR_KEY`, get test GNOT at https://faucet.gno.land (Onyx), then:

   ```bash
   scripts/deploy.sh YOUR_KEY YOUR_G1_ADDRESS
   ```

   The script deploys the five packages in order and waits for each to be approved on Onyx.

## About the sample data

The well realm is counted by Headcount like any other realm. Most of its people are test wallets run by the author, so that the charts have real days to show: the wallets that `scripts/activity.sh` creates and funds, and the one that tosses a coin in the recording above. The well's page says so. Toss a coin from your own wallet and you are counted like everyone else. No other realm is touched by that script.

## Credits and license

Built on the Gno standard library and the test helpers `p/nt/uassert` and `p/nt/testutils`. Code deployed on gno.land is published under the GNO Network General Public License, as the network terms require. See [LICENSE](LICENSE).
