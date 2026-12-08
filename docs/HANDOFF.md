# Handoff

Where the last chat left off. A chat that ends a stretch of work brings this up to date.

## Shipped

- **0.1.0** (Dec 2, 2026): live material prices at the auction house, disenchant values for green, blue and purple
  weapons and armor, tooltip lines, `/df` commands. The repository's ground rules: `CLAUDE.md`, `CHANGELOG.md`,
  `docs/CODE-OVERVIEW.md`, the plan in `docs/PLAN.md`, the fake client and tests in `tests/`.
- **0.2.0** (Dec 8, 2026), the owner's asks: the material price average over 1 minute (a setting); the Disenchant Flips
  window with every feature on a button; the options panel under Options > AddOns; a minimap button. `/df` opens the
  window now, `/df help` prints what `/df` used to. 195 checks on the fake client.

- **0.3.0** (Dec 8, 2026): renamed to **Disenchant Flips** (the owner's choice): folder `DisenchantFlips`, saved settings
  `DisenchantFlipsDB` (they start fresh: the old file is named after the old folder), command `/df` (`/eh` still works).

## Not tested in the game yet

Everything in 0.1.0 to 0.3.0. First things to look at:

1. `/df check`: every material's item ID gives the expected name (three were checked in the game already: 10940,
   10939, 10978; the other 21 against Wowhead's Forever database).
2. At the auction house for a few minutes, then `/df prices`: every listed material reads "live".
3. The tooltip lines on a few greens, next to TSM's "Disenchant Value".
4. Esc > Options > AddOns > Disenchant Flips: the sliders and tick boxes show and change the settings. It is built with
   the calls in Forever's own settings readme (`Blizzard_Settings_Shared/Blizzard_ImplementationReadme.lua`, 1.60.1),
   never opened in the game.
5. The window: dropping an item on the slot (it should go back to its bag), the buttons, moving it.

## Open threads

- **There is no `main` branch yet.** Everything is on `claude/enchanting-addon-quickstart-ppo2fk`. The changelog's
  Build link and `CLAUDE.md`'s rules assume `main`; the owner was asked (at 0.1.0) whether to make it from this branch
  and has not said yet.
- **Next: 0.4.0, the comparison with TSM, then 0.5.0, the scanner** (`docs/PLAN.md`, section 3): browse per level band, cheapest first, and a Deals list in
  the window. The game checks in `docs/PLAN.md`, section 9 (does the level filter mean required level? does one browse
  row cover every suffix?) are best done before or alongside it.
- The disenchant table is the guides'. TSM's Forever odds agree (within 1% on one item). Measured results replace it in
  0.7.0.
