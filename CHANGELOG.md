# Changelog

Newest first. Each entry says what changed, what to watch for, what was not tested in the game, and whether saved
settings changed. The `Build:` line is the download for going back to that version.

## 0.3.0

Build: newest on main ([zip](https://github.com/usshadowop/enchant_helper/archive/refs/heads/main.zip))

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
