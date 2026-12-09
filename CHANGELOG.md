# Changelog

> **RETIRED on 2026-12-09. Do not update or add anything in this repository.** Disenchant Flips is now part of
> Item Sniper (its Enchant feature, from Item Sniper 1.134.0), and all work is in `usshadowop/item_sniper`. This
> repository is kept as it is, at Disenchant Flips 0.10.0, for the record only.

Newest first. Each entry says what changed, what to watch for, what was not tested in the game, and whether saved
settings changed. The `Build:` line is the download for going back to that version.

## 0.10.0

Build: newest on main ([zip](https://github.com/usshadowop/enchant_helper/archive/refs/heads/main.zip))

**Your report: session 1 said "Disenchanted 7 of 7" but "Materials made: none yet", so its potential profit was only
what you spent. And your ask: count the sales the Auctions tab shows as "Sold ... Incoming Amount" before their mail
comes.** Saved settings gained one table (`pending`); older settings load as they are.

- **Why no materials were counted (most likely).** With auto loot, a disenchant opens and closes a loot window, and
  0.9.0 stopped listening when it closed. The game's "You receive loot" lines seem to come just after that, so none
  were heard. The reading now goes on 2 seconds past the window.
- **A second way to read them: your bags.** The addon now notes how many of each dust, essence and shard you have
  when you press, and counts what the bags gained after the disenchant. That is used when no loot line reads, so a
  chat line in an unexpected form no longer loses the materials. The chat line then ends "(read from your bags)".
- **If nothing reads either way**, the chat line says "no materials seen in chat or in your bags", shows up to three
  loot lines that did not read (send me those), and says how to add the materials by hand.
- **Adding materials by hand**, for session 1: `/df addmats 1 auctions` adds every dust, essence and shard you have
  up on the auction house (listed and sold, as the Auctions tab last showed them) to session 1. Or one at a time:
  `/df addmats 1 4 Soul Dust` (a minus count takes some off). Sales already counted that no session had made are
  then given to that session. Use `auctions` once, and only when those auctions all came from that session.
- **Sold, gold on its way.** Whenever you open the Auctions tab at the auction house, the addon reads your sold
  materials there ("Sold: ... Incoming Amount") and shows them in the session as "Sold, gold on its way". They count
  in the **potential profit** at once. When you take the mail's gold (about an hour later), they move to **Sold** and
  the **profit**, once, never twice. `/df sales` lists what is on its way.
- A fix found while testing: a sale mail whose gold never came (bags full, say) could be counted as the next mail in
  its place. It is now dropped after 10 seconds.
- The Sessions & disenchant window is a little taller, so its extra lines fit.

What to watch for:
- Open the Auctions tab once per visit to have your sold auctions read; the addon does not ask for the list itself.
- The incoming amount is taken as the tab shows it (the row's buyout). If a stack of several sells, check that
  "gold on its way" matches the tab; if it is a multiple of it, tell me.
- When you disenchant, the chat line should list the materials. If one says "(read from your bags)", the loot lines
  still did not read: send me one of them.

Not tested in the game: all of it (733 checks on the test client). Saved settings: new table `pending`; sessions may
gain `added` (materials added by hand).

## 0.9.0

Build: `71ba530` ([zip](https://github.com/usshadowop/enchant_helper/archive/71ba5306d7477b3b1c093dcef5c11838215dc76b.zip))

**Your ask: numbered sessions that end when tapped out or with an End session button, a window to disenchant what a
session bought, the value of the materials it made, profit from what sells, and your own drop rates per item. Also
the mouse wheel as a tick box on the main window.** Saved settings gained four tables and one setting (below); older
settings load as they are.

- **Sessions.** Every purchase belongs to a numbered session (session 1 opens by itself). A session ends by itself
  when less than 5% of Most per session is left ("tapped out"), or when you press **End session** (the main window, the
  new window, or `/df session end`). Between sessions nothing is bought: the Buy button reads **Start session 2** and
  a click on it starts the next one (the key and the wheel never start one). An open session carries on across
  logins and `/reload`. `/df session` shows the open one, `/df session 3` an older one.
- **Sessions & disenchant window** (`/df de`, or the new button in the main window). It shows a session (the open one;
  `<` and `>` step through the others): what it bought and spent, how many are disenchanted, the materials made,
  what the unsold ones are worth at today's prices after the cut, what has sold, the profit so far, and the
  potential profit. Under it, the items to disenchant, oldest first, and how many are still not in your bags.
- **One press, one disenchant.** The **Disenchant next (N left)** button casts Disenchant on the first item of the
  list. Bind a key to it with `/df dekey F9` (`/df dekey none` unbinds it). The game lets no addon cast by itself, so
  each disenchant is a press. Nothing happens in combat. Only items the addon bought in a session go in the list:
  never a bound item, never one on the Ignore list, never one the vendor pays more for.
- **The log.** After each disenchant, the loot lines in chat say what it gave ("Disenchanted [item]: Strange Dust x2"
  in chat). That goes to its session and to the item's own table.
- **Sales.** When you take the gold of an "Auction successful" mail for a dust, essence or shard, the sale is counted
  to the sessions that made that material, oldest first (as you agreed). Materials no session made are not counted.
  `/df sales` lists the last ones.
- **Your own drop rates.** `/df detable` lists the items you have disenchanted; `/df detable <item>` shows yours
  beside the guide table. They show beside the table in a deal's value breakdown. New option **Use my drop rates
  after** (Options, section Disenchanting): once an item has that many disenchants, yours replace the table in its
  value. 0 to start with: never.
- **Mouse wheel buys** is now a tick box under the Buy button. The line beside the Buy button now reads "Session 3:
  bought 12 for 31g of 200g".

What to watch for:
- **Take what you bought out of the mailbox first.** Items still in the mail show as "not in your bags yet".
- Purchases made before 0.9.0 have no session and are not in the list to disenchant; disenchant those by hand.
- The window does not open or close in combat, and Escape does not close it (it holds a button the game protects):
  use the X.
- If a disenchant says "no materials seen in chat", the loot lines did not match: tell me what the chat line said.
  With auto loot off, take the materials from the loot window within a minute; they count when it closes.
- Spamming the disenchant key should do nothing while a cast runs. If an item is ever equipped by it, stop and tell
  me.
- A sale is counted only when its gold reaches your bags from the mail while this addon is loaded.

Not tested in the game: all of it. Built and checked on the test client only (712 checks). Saved settings: new
tables `sessions`, `sessionOpen`, `sales`, `detable` and the setting `ownRates`; the purchases list gains `session`,
`de` and `mats` on each entry.

## 0.8.0

Build: `ba7bf26` ([zip](https://github.com/usshadowop/enchant_helper/archive/ba7bf26ddf385dba3033dd55cd704efe3487c6aa.zip))

**Your ask: no buying until the first average scan is done, a "Warming up" countdown at the top of the window that
turns to "Live", and beside it how long ago the last average scan finished.** Saved settings did not change.

- **Buying waits for the first average scan.** On top of the Warm-up setting, nothing is bought (by the key, the
  button, a row's click or the right-click menu) until the first average scan of this visit is done. With a 1 minute
  scan every 5 minutes that is when the first scan's last reading is in; with the scans running into each other (the
  "always" setting) it is once the readings have run for the scan length (1 minute to start with). Leaving the
  auction house for more than 5 minutes, or a `/reload`, means a new first scan.
- **The top of the window**, after "Disenchant Flips": "Warming up 2:45" in orange, counting down to when buying may
  start (whichever comes last, the Warm-up or the first scan), then "Live" in green; "Not live" in grey with the
  auction house shut. Beside it, in small grey: "last scan 3 min ago" (with pauses between scans), "first scan
  running", or "last reading 9 s ago" (with the scans running into each other, there is no "last scan").
- The countdown also shows wherever the warm-up was given as "40 of 180 s": the state line ("Warm-up: 2:45 left"),
  the greyed-out deals and what a press says ("the warm-up is not done (0:47 left, the first average scan)").

What to watch for: your Warm-up is 3 minutes, so buying still starts 3 minutes after you open the auction house even
though the first scan is done after 1. If you want buying to start the moment the first scan ends, set Warm-up to
0 or 1 minute (Options, or `/df warmup 60`). The words beside "Live" stop short of the version number; if they are
ever cut off with "...", tell me.

Not tested in the game: all of it. Built and checked on the test client only (633 checks).

## 0.7.0

Build: `1eba135` ([zip](https://github.com/usshadowop/enchant_helper/archive/1eba135b7120c0ccbe000aade7fb067e4177d84f.zip))

**Your three asks: a right-click menu, taking items off the Ignore list, the value math in the window's tooltips, and
average scans of the materials.** Saved settings did not change: `average` and `matsEvery` keep their values and
meaning shifts as below; older settings load as they are.

- **Right-click menu.** A right-click on a row of the Deals list no longer ignores the item at once: it opens a small
  menu at the mouse with "Buy this one" (greyed out when a press would not buy it; hover it for why), "Add to the
  Ignore list", "Show the value math in chat", "Open the Ignore list" and "Cancel". Escape closes it. The same menu
  opens on a right-click in the Ignore list, with "Remove from the Ignore list" for an ignored item.
- **Removing items from the Ignore list.** Each ignored item now has a **Remove** button, and the "Show: ignored only"
  button at the top switches to just the items you ignored (the menu's "Open the Ignore list" opens it that way). A
  removed item stays listed, unticked, until you close the list, so a slip can be ticked back. Unticking still works.
- **The value math in the tooltip.** Hovering a deal in the window (or the Item value slot) now shows how its value is
  worked out, line by line: each material as chance x count x price (and whether that price is live, from how many
  readings, or older or TSM's) = what it adds; the sum (the disenchant value), TradeSkillMaster's own value beside it
  to compare, minus the auction house cut, minus your margin, the vendor price, what to buy at or under, and for a
  deal the buyout and the profit. It uses the prices of this moment, so on a deal found a while ago the figures can
  differ a little from the row's.
- **Average scans, as you described them.** Two settings, under Options > Material prices:
  - **Average scan length** (was "Price average", 1 minute to start with): how long one scan reads the dusts,
    essences and shards, a reading every 15 seconds (a 1 minute scan is 5 readings). The live price is their average.
  - **New average scan every** (was "Read materials every", 15 seconds to start with): how often a new scan starts,
    counted start to start. The first scan starts as soon as you open the auction house.

  How they work together: with a 1 minute scan every 5 minutes, opening the auction house starts a scan; for a minute
  the materials are read every 15 s, then reading stops and those 5 readings' average is the price. 5 minutes after
  that scan started, a new one runs for a minute, and when it ends its average takes over. In between, the deal scan
  has the auction house to itself. When the interval is no longer than the scan length plus 15 s (as with the 15 s
  you start with), the scans run into each other: the materials are read every 15 s and the price is the average of
  the last minute, exactly as before. The window's materials button now reads "Avg scan: always" and steps through
  always, 2, 5, 10 and 15 minutes (skipping steps too short to pause after a long scan); `/df matscan 5m` and
`/df average 90` still set them. The window's state line says
  "average scan running, 2 of 5 readings" or "next average scan in 3 min".

What to watch for: buying still waits for the warm-up (3 minutes of readings, two at least). With a 1 minute scan
every 5 minutes it is done 3 minutes after you open the auction house; set Warm-up to 1 minute if you want buying to
start right after the first scan. Leaving the auction house in the middle of a scan throws that scan away and starts
a new one when you are back; coming back before the next scan is due waits for it, unless waiting would leave more
than 5 minutes without a reading (that would restart the warm-up), and then a scan starts at once. If the deal scan
holds the auction house past a reading's 15 s mark, that reading is skipped rather than sent late in a rush. If you
set "Read materials every" to a minute or less in 0.6.0, that now means "always" again: a reading every 15 s, more
requests than 0.6.0 sent at that setting. After a `/reload` the last scan is not remembered, so the prices show as
older until the first new scan has a reading. After more than one interval away,
the last scan's prices show as older ("last read ... ago") until a new scan has readings.

Not tested in the game: all of it. Built and checked on the test client only (621 checks). A second read of the code by
another agent found six things in the average scans and the button; all fixed before release.

## 0.6.0

Build: `49f4592` ([zip](https://github.com/usshadowop/enchant_helper/archive/49f45926818de959d7ff3ffa07a7c962f9fac1a3.zip))

**Your four asks: a warning before buying an item TradeSkillMaster has no disenchant value for, the greens that cannot
be disenchanted left out, an Ignore list, and how often the materials are read.** Saved settings gain four keys
(`warnNoTSM`, `warnOverTSM`, `matsEvery`, `ignore`); older ones still load, with these filled in.

- **A question before a risky purchase.** When the next press (key, Buy button, wheel or a row's click) would buy an
  item TradeSkillMaster has no disenchant value for at all, it buys nothing and asks instead: "Buy anyway" (that click
  buys it; the item is not asked about again until you log out or /reload), "Don't buy" (passed over until then;
  Escape does the same), or "Ignore item" (onto the Ignore list for good). "Buy anyway" is greyed out for the first
  moment, so the second click of a quick double click cannot buy before you read it. Deals it would ask about are
  marked **(check)** on the Deals list. Off: Options > Buying > "Warn: no TSM disenchant value". It needs TSM; without
  TSM, or with TSM holding no prices for Forever, nothing is asked.
- **My addition, not your ask: a second warning when our value is far over TSM's.** Your screenshot showed
  Firestarter worth 45s here and 11s at TSM. Above 200% over TSM's value (three times it, before the cut) the same
  question opens. Set it under Options > Buying > "Warn: over TSM's value by"; 0 turns it off. Tell me if you want a
  different default.
- **Greens that cannot be disenchanted, left out.** The four wands an enchanter makes (Lesser and Greater Magic Wand,
  Lesser and Greater Mystic Wand) are never valued, listed or bought; they filled your screenshot's Deals list. That
  is the only list I found (warcraft.wiki.gg's Disenchanting page); it is general, not checked on Forever. Anything
  else the game refuses to disenchant: put it on the Ignore list.
- **The Ignore list.** The window's "Ignore list" button or `/df ignore` opens a menu of every deal now (the most profit
  first) and everything already ignored, a tick beside each; ticked items are never deals and never bought. "No TSM
  value" in orange marks items TSM has no disenchant value for. Drop an item on its slot to add it. A right-click on a
  row of the Deals list ignores that item too. `/df ignore <item>` adds or removes one, `/df ignore list` prints them.
  Kept between sessions.
- **How often the materials are read.** Options > Material prices > "Read materials every" (15 seconds to 15 minutes),
  the window's "Materials every ..." button (a click: 15 s, 30 s, 1, 2, 5, 10 minutes; right-click goes back), or
  `/df matscan 5m` (also `/df matscan 90` or `2:30`). With readings far apart, the live price always counts the newest
  reading, the warm-up is not restarted between two readings, and it needs two readings before buying. Leaving the
  auction house for more than 5 minutes still restarts the warm-up.

What to watch for: the question popping up on deals you trust (TSM may not know an item: Buy anyway, or set the
warnings off); `/df prices` and the window's status line say how often the materials are read now.

Not tested in the game: all of it. Built and checked on the test client only (549 checks).

## 0.5.1

Build: `69b6cb5` ([zip](https://github.com/usshadowop/enchant_helper/archive/69b6cb57c29a4fdb0c26bf5277ffecb987c13e65.zip))

**Fixes to buying and scanning, found by a second read of the code before you got 0.5.0.** Nothing new to learn; the
addon behaves as 0.5.0 describes, minus these mistakes. Use this version, not 0.5.0.

- **A buyout the auction house refuses no longer blocks everything else.** In 0.5.0 a refused auction stayed the best
  deal, so every press tried it again and nothing else was ever bought. Now such an auction is passed over for 10
  minutes and the next press buys the next deal. When the refusal was no fault of the auction (the auction house was
  busy, it did not answer, not enough gold) it is passed over for half a minute. Its row is greyed out meanwhile; hover
  it for the reason.
- **Auctions of your other characters are never deals.** The auction house does not sell you your own account's
  auctions (the game's own window greys their Buyout out). 0.5.0 left out only the auctions of the character you are
  on, so an alt's cheap listing would have been the refused auction above.
- **The session limit counts a purchase that got no answer.** When a buyout ended in an error or silence, 0.5.0 forgot
  its price at once, though it may still have gone through. It now counts against "Most per session" for a minute, or
  for good if its "Bought" arrives late.
- **Switching the scan off in the middle of a band no longer stops the material prices.** In 0.5.0 `/df scan off` at
  the wrong moment left the scan holding the auction house's list, and the materials were never read again until the
  auction house was closed and opened.
- **"Buy on TradeSkillMaster values" no longer skips the half-hour rule.** With it ticked, a deal resting on a material
  reading older than half an hour was bought. It is not any more.
- **The game's own auction house window open beside the addon.** Its Buy tab uses the same list as the scan. If you
  scroll it, the rows it fetches are now read as the scan's next rows (0.5.0 would have skipped a page). If you type a
  search there while the scan is reading a band, the scan stops reading that band for this pass and concludes nothing
  from it (0.5.0 could have taken your search's rows for the band's and dropped deals).
- **An auction house answer that arrives empty first.** The game can announce a list a moment before its rows are
  there. The scan now takes the rows when they come, and takes no deal off the list for an empty answer. The
  materials' reading waits a second for the rows; a reading with no price in it no longer counts toward the warm-up.

- **The trace says more about a press.** With `/df trace on` the game's own word on each request is written down too
  (queued, sent, dropped). That answers the open question from 0.5.0: what the game does with a press while it is
  still busy with the scan's last request. The game's own window sends its buyouts without waiting, which suggests
  such a press is queued and goes through a moment later; that is a reading of the game's code, not seen in the game.

Watch for:
- A deal that stays greyed out after "Not bought": that is the 10 minutes (or half a minute). The tooltip says "the
  auction house refused its buyout a moment ago" and why.
- Everything under 0.5.0's "Watch for" still stands, the first purchase most of all.

Not tested in the game: all of it, like 0.4.0 and 0.5.0. Whether the game really announces an empty list first, and
what its own window does to the list while the scan runs, are guesses from how Item Sniper has seen it behave; the
trace (`/df trace on`) shows both.

Saved settings: unchanged.

## 0.5.0

Build: `2e29e74` ([zip](https://github.com/usshadowop/enchant_helper/archive/2e29e74ec4b2e85d9021056b3845bebddee3e9a0.zip))

**Press to buy: the addon now buys.** The scanner finds the deals; each press buys one, the deal with the most profit
first. The game lets no addon buy without a press, as with Item Sniper.

- **What counts as a press:**
  - **A key.** Bind it under Esc > Options > Keybindings > AddOns ("Disenchant Flips: buy the best deal"), or type
    `/df key F8` (any key name; `/df key none` unbinds). One keystroke buys one item.
  - **The Buy button** at the bottom of the window. It shows what the next press costs ("Buy: 3s"); the line above it
    says what will be bought, or why nothing is.
  - **A click on a row of the Deals list** buys that row, not the best one.
  - **The mouse wheel**, if you turn it on ("Mouse wheel buys" in the options, or `/df wheel on`; off to start with,
    as in Item Sniper). While the auction house is open every tick is a press and the wheel does not zoom the camera;
    lists and chat still scroll. The wheel is given back when the auction house closes.
- **One purchase at a time.** A press while one is on its way does nothing. While it is on its way the scan waits.
  Then chat says "Bought ... for ...: worth ..., ... profit", or "Not bought: ..., that auction is gone" when someone
  was faster. **What you buy comes by mail**, as with Item Sniper.
- **What is never bought** (such a deal stays on the list, greyed out; hover it for the reason):
  - anything before the warm-up is done;
  - a deal whose worth leans on **TradeSkillMaster** (marked TSM: purples, blues under item level 20, a material the
    auction house has never listed). Your rule: live data beats TSM's. "Buy on TradeSkillMaster values" in the
    options turns that on if you want it;
  - a deal resting on material prices read more than half an hour ago;
  - a deal that costs more than **Most for one item** (`/df cap item <gold>`), or that would take the session past
    **Most per session** (`/df cap session <gold>`; a session is login to logout or `/reload`). 0 means no limit;
  - a deal that makes less than **Least profit** (`/df minprofit <silver>`; 0 to start with);
  - anything you cannot pay for, and your own auctions.
- **I set the limits to 20 gold for one item and 200 gold per session to start with.** That is my guess at a seat belt,
  not your decision: this version has never run in the game, and a wrong value (one odd material price) could
  otherwise cost a lot in a few presses. Change them to what suits you, or set them to 0.
- **What was bought is remembered** (the item, what you paid, what it was worth, which auction house, when; the last
  1000). `/df bought` lists the last ten and the session's total. The disenchant step (0.6.0) will work from this
  list.
- `/df buy off` stops all buying (presses do nothing); `/df buy` alone says how things stand: the key, the limits,
  what the session spent, what the next press would buy.
- New in the options, under Buying: Buy at a press, Mouse wheel buys, Most for one item, Most per session, Least
  profit, Buy on TradeSkillMaster values.

Watch for (none of this could be checked without the game):
- **The first purchase.** Start with something cheap: click a cheap row, or lower the item limit (`/df cap item 1`).
  Does chat say "Bought", does the gold go, does the item come by mail, does it leave the list?
- **A press that seems to do nothing.** The addon sends the buyout the moment you press, even if the game is still
  busy with the scan's last request (Item Sniper does the same). If the game ignores such a press, you will see no
  "Bought" and, 3 seconds later, "The auction house did not answer the buyout". If that happens often, tell me: the
  fix is for the scan to stand back while there is something to buy. A trace (`/df trace on`) shows it: every press
  is written down with the state of the game's request gate.
- **The key binding** shows under Esc > Options > Keybindings > AddOns, and `/df key F8` survives a `/reload`.
- **A deal the vendor pays more for** can make as little as 1 copper. If such purchases annoy you, set a least profit
  (`/df minprofit 50` is 50 silver).
- The window is taller again (the Buy button is at the bottom).
- The scanner's open questions from 0.4.0 still stand; if the list was wrong there, do not buy from it.

Not tested in the game: all of it. The buying call and its answers are the ones Item Sniper uses for gear.

Saved settings: kept. Six new settings and the list of purchases (`bought`). Going back to 0.4.0 works; it ignores
them.

## 0.4.0

Build: `7b622a8` ([zip](https://github.com/usshadowop/enchant_helper/archive/7b622a8aafdd602ddd850ea7ebc04c44a50d2cc1.zip))

**The scanner: the addon now looks through the auction house for weapons and armor that cost less than they are worth
disenchanted, and lists them. It still buys nothing** (that is 0.5.0).

- **The scan.** While the auction house is open the addon goes round the 11 level bands of the disenchant table, over
  and over, one request a second. For each band it asks the auction house for the green, blue and purple weapons and
  armor of those required levels, cheapest first, and reads only as far as the price where nothing can be worth buying
  any more. Whatever is listed at or under its buy price gets a closer look (the same search the game does when you
  click a row), and every auction at or under the buy price, that is not your own, is a deal. A round takes about as
  many seconds as there are bands with prices plus deals to look at; a deal that stays as it was is looked at again
  once a minute, not every round.
- **The Deals list**, at the bottom of the window (which is taller and a little wider): the item, its buyout, what it is
  worth after the cut, the profit; the best first, eight at most. Hover a row for the item's tooltip. Above it: which
  band is being read and how long the last round took. The rows are grey until the warm-up is done. `/df deals` prints
  the list in chat.
- **The material prices keep their 15 seconds.** The scanner and the price reading take turns; the prices go first.
- **A deal is always valued at this moment's prices.** If a material gets cheaper, or you raise the margin, a deal that
  no longer pays leaves the list at once. A deal nobody has seen for 3 minutes (you walked away) is dropped.
- **"Scan for deals"** (Options > AddOns > Disenchant Flips > Buying, or `/df scan on|off`): on to start with. `/df scan`
  also says how many requests the scan has made.
- **A trace** (`/df trace on`, or the tick box under "Finding faults"): writes down every request, answer and deal, so
  you can show me what the game really answers. It is saved when you `/reload` or log out, in
  `WTF\Account\<account>\SavedVariables\DisenchantFlips.lua` (the part called `DisenchantFlipsTrace`). `/df trace show`
  prints the last lines in chat, `/df trace off` stops it, `/df trace clear` empties it. Off to start with.

Watch for (none of this could be checked without the game):
- **Does the list fill?** Open the auction house, wait for the warm-up, watch the Deals list for a few minutes. With a
  20% margin there may honestly be none; try `/df margin 0` for a moment to see rows appear.
- **If it stays empty, or shows nonsense: `/df trace on`, leave the auction house open for two minutes, `/reload`, and
  send me the SavedVariables file.** The trace answers the open questions: whether the level filter works, whether the
  rows come cheapest first, what a random-suffix item ("of the Monkey") looks like.
- **A deal on the list should look right on the auction house itself**: search the item, the cheapest buyout should be
  the one listed (unless someone just bought it).
- The game's own auction house window may flicker or change its list while the scan runs: the scan uses the same
  requests the window does. Tell me if it gets in the way.
- Run it without Item Sniper, as agreed: both scanning at once would fight over the one request a second.
- Known limit: an item worth more than its band's table says (the vendor pays more, or TradeSkillMaster's value for a
  purple or a low blue) is only found while it is listed at or under the band's table price.

Not tested in the game: all of it. The headless tests cover it against a fake auction house built from Forever's own
interface code, which says what the requests look like but not how the server answers.

Saved settings: kept. Two new settings (Scan for deals, Trace) and a new saved table for the trace. Going back to 0.3.0
works; it ignores them.

## 0.3.0

Build: `914b5f3` ([zip](https://github.com/usshadowop/enchant_helper/archive/914b5f37716983590e0739a1344b684cb03f6de4.zip))

**Enchant Helper is now Disenchant Flips** (your choice). Nothing else changed.

- **The folder is `DisenchantFlips`.** Delete the old `Interface\AddOns\EnchantHelper` folder when you put the new one
  in. If both are installed, both read the auction house and both add tooltip lines; Disenchant Flips says so in chat
  at login.
- **The command is `/df`** (or `/disenchantflips`). `/eh` still works.
- The window, the options panel (Options > AddOns > **Disenchant Flips**) and the minimap button carry the new name.

Watch for:
- The AddOns list at the character screen shows Disenchant Flips, and no Enchant Helper.

Not tested in the game: the rename itself, and everything from 0.1.0 and 0.2.0.

Saved settings: **start fresh.** The game keeps an addon's saved settings in a file named after its folder, so the new
name cannot read the old file (`EnchantHelper.lua` under `WTF\Account\<account>\SavedVariables`, which you can delete).
Lost with it: any setting you changed from its starting value, and the material price readings, so the warm-up starts
over at the auction house. Going back to 0.2.0 or older finds its old file again.

## 0.2.0

Build: `5742833` ([zip](https://github.com/usshadowop/enchant_helper/archive/5742833745834c4b59761155f18ceb9a1edbbd67.zip))

**A window with every feature on a button, the options in the game's Options menu, a minimap button, and material
prices averaged over 1 minute.** Still nothing is bought; the scanner comes next (0.3.0).

- **The Enchant Helper window.** `/eh` (or a left-click on the minimap button) opens and closes it; Escape or the X
  closes it; drag it to move it, and it opens where you left it. In it:
  - **At the top, the state of things**, updated every second: which auction house and its cut, the margin, how many
    materials have a live price, the price average, the warm-up, and whether the auction house is open.
  - **Item value:** drop a weapon or armor piece on the slot (or click the slot holding one on the cursor; the item goes
    back to its bag). It shows the disenchant value after the cut and the price to buy at, or that the vendor pays
    more. Hover the slot for the item's tooltip with the addon's lines; click it for the whole working in chat;
    right-click empties it.
  - **Auction house cut:** Auto, Faction, Neutral (the same as `/eh ah`). The one in use stays lit.
  - **Material prices**, **Check item IDs**, **Status and commands** (they write in chat, as `/eh prices`, `/eh check`
    and `/eh help` do), **Options**, **Tooltip lines: on/off**, **Minimap button: shown/hidden**.
- **Options > AddOns > Enchant Helper** (Esc > Options > AddOns): every setting as a slider or tick box, in sections:
  Buying (margin, warm-up), Material prices (price average, bait guard), Auction house cut (your faction's, neutral),
  Display (tooltip lines, minimap button), and a button that opens the window. The panel's Defaults button puts them
  all back. `/eh options` opens it. A change made by a command shows on the panel at once.
- **A minimap button** (the enchanting icon): left-click the window, right-click the options, drag it along the edge to
  move it. It starts at a different spot from Item Sniper's, so the two do not overlap. `/eh minimap on|off`.
- **Material prices: the average of the last minute** (was 5 minutes; your choice). A price follows the market faster
  now; away from the auction house, a price older than a minute shows as "N min old" instead of "live". It is a setting
  ("Price average", 15 s to 10 min; `/eh average <seconds>`). The warm-up still allows a 5-minute break, so a trip to the
  mailbox does not restart it.
- **`/eh` alone opens the window now.** What it used to print (the state of things and every command) is `/eh help`.

Watch for:
- The options panel under Esc > Options > AddOns: the sliders show their values ("20%", "1 min"), and moving one
  changes the setting (`/eh help` shows the margin, for one).
- Dropping an item on the window's slot: the item should go back to its bag, not stay on the cursor.
- The minimap button's position next to other buttons.

Not tested in the game: everything in this version (built and tested on the fake client only). The options panel uses
the calls Forever's own client code documents (its settings readme, 1.60.1), but has not been opened in the game.

Saved settings: three new ones, filled in by themselves: `average` (60), `minimap` (shown, where on the edge),
`window` (where the window was left). Nothing old changed; 0.1.0 ignores them if you go back.

## 0.1.0

Build: `4a59977` ([zip](https://github.com/usshadowop/enchant_helper/archive/4a59977671029ca34da2420aa689565d1dd6e1f3.zip))

**The first version: what weapons and armor are worth disenchanted, from the auction house's live prices.** Nothing is
bought yet; that comes with 0.3.0 (see `docs/PLAN.md`).

- **Material prices, read live.** While the auction house is open, the addon reads every dust, essence and shard (24
  materials) every 15 seconds, in one request. Each house keeps its own readings: your faction's and the neutral one
  (Booty Bay, Gadgetzan, Everlook), told apart by the zone you are in.
- **A material's price** is the average of the last 5 minutes of readings, leaving out a reading more than 20% under the
  rest (a bait). With no recent reading: the last one, with its age. With none ever at this house: TradeSkillMaster's
  market value, marked "TSM". With none at all: no price.
- **The disenchant value** of any green, blue or purple weapon or armor: the guides' table (armor 75% dust, 20% essence,
  5% shard; weapons the other way round; blues a shard) with those prices, after the cut of the house you are at (5% or
  15%). Purples, and blues under item level 20, use TradeSkillMaster's own disenchant value (the sources give no counts
  for them, or disagree), marked "TSM".
- **The vendor price is a floor:** an item the vendor pays more for says so.
- **Tooltip lines** on those items: the value after the cut and where its prices came from ("live", "12 min old",
  "TSM"), and what to buy it at (20% under). Hold Shift to see each material, its chance and price.
- **Commands:** `/eh` (the state of things and the commands), `/eh value <item>` (the value and how it is made up),
  `/eh prices` (every material's price and where it comes from), `/eh check` (each material's item ID against the name
  the client gives), `/eh margin <percent>`, `/eh warmup <seconds>`, `/eh ah` (which house; `neutral`, `faction` or
  `auto` to set it), `/eh tooltip on|off`, `/eh version`.

Watch for:
- `/eh check` once in the game: it should say "24 named as expected". Any line it prints names a wrong item ID.
- After a few minutes at the auction house, `/eh prices` should show "live" on every material that is listed. A
  material that stays "TSM" or "no price" while it is listed means the reading does not work as expected: report it.
- The tooltip numbers next to TradeSkillMaster's "Disenchant Value". Ours uses live prices, so they differ a little;
  a big gap means something is off.

Not tested in the game: everything in this version (it was built and tested on the fake client only). In particular,
that one `SearchForItemKeys` answers all 24 materials, and the tooltip lines.

Saved settings: new (`EnchantHelperDB`).
