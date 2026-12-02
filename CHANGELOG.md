# Changelog

Newest first. Each entry says what changed, what to watch for, what was not tested in the game, and whether saved
settings changed. The `Build:` line is the download for going back to that version.

## 0.1.0

Build: newest on main ([zip](https://github.com/usshadowop/enchant_helper/archive/refs/heads/main.zip))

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
