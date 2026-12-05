# Headcount — demo video script

Length: about 2 minutes 30 seconds. Screen recording of the live Onyx testnet, with voice-over.
Every number on screen must come from the chain at recording time; the narration below uses no numbers for that reason.

| # | Time | Screen | Voice-over |
|---|---|---|---|
| 1 | 0:00–0:12 | The board front page: `onyx.testnets.gno.land/r/nym-headcount001/headcount/board`. Slow scroll over the realms table. | Every app says it has users. On gno.land, nobody can check that number. Headcount can. |
| 2 | 0:12–0:30 | The well's page. Zoom on the code block `headcount.Tag(cross(cur), "toss")`. | A realm adds one line. From then on, Headcount counts the people who use it, in a separate realm with no owner. |
| 3 | 0:30–0:58 | Click **Toss a coin**. The Actions page shows the `gnokey` command. Run it in a terminal with a fresh wallet; `OK!` appears. Back on the board, reload: a new ring is there. | Let's be counted. I toss a coin from a brand new wallet. The transaction goes through, and there I am: a new ring. |
| 4 | 0:58–1:30 | The well's board page. Point at a solid red dot, a ring, and a dot with a centre mark. Scroll to "People per day". | Every dot is one person. Solid red: they came back on another day. A ring: they came once. A centre mark: they were here today. Below, every day of the last month, one dot per person. On this sample realm, most of these people are my own test wallets, and the well's page says so. |
| 5 | 1:30–1:50 | Scroll to "The numbers". In a terminal, run `gnokey query vm/qeval -data 'gno.land/r/nym-headcount001/headcount.Users("gno.land/r/nym-headcount001/well")' -remote https://rpc.onyx.testnets.gno.land:443`. The same number appears. | Each number comes with the function that returns it. Anyone can ask the chain directly and get the same answer. |
| 6 | 1:50–2:10 | The `/how` page of the board, section "What gets counted". Highlight `cur.Previous()`. | Why trust it? The realm is named by the VM. The person is the wallet that signed. Neither is an argument, so neither can be faked. And a wallet made to press a button once never counts as someone who came back. |
| 7 | 2:10–2:22 | The well's board page with `?users=50&calls=500&active=20` in the address. The Targets table. | Put goals in the address and see how far you are. For example, the retention targets of this hackathon. |
| 8 | 2:22–2:35 | Back to the board front page. Title text: "Headcount. One line. Real people." | Headcount. One line of code, and a number nobody can edit. |

## Recording notes

- Record at 1280 × 800, light theme, browser zoom 100%. Hide bookmarks and extensions.
- Scene 3 needs a funded wallet that has never tossed a coin, so that a new ring appears. Create it just before recording and fund it with 1 GNOT from the testnet faucet or from the deploy key.
- Keep the cursor still while the voice explains a chart; move it only to point.
