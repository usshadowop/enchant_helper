# Handoff

Where the last chat left off. A chat that ends a stretch of work brings this up to date.

## Shipped (Dec 2, 2026)

- **0.1.0**: live material prices at the auction house, disenchant values for green, blue and purple weapons and armor,
  tooltip lines, `/eh` commands. See `CHANGELOG.md`.
- The repository's ground rules: `CLAUDE.md`, `CHANGELOG.md`, `docs/CODE-OVERVIEW.md`, the plan in `docs/PLAN.md`, the
  fake client and tests in `tests/` (115 checks).

## Not tested in the game yet

Everything in 0.1.0. First things to look at:

1. `/eh check`: every material's item ID gives the expected name (three were checked in the game already: 10940,
   10939, 10978; the other 21 against Wowhead's Forever database).
2. At the auction house for a few minutes, then `/eh prices`: every listed material reads "live".
3. The tooltip lines on a few greens, next to TSM's "Disenchant Value".

## Open threads

- **There is no `main` branch yet.** Everything is on `claude/enchanting-addon-quickstart-ppo2fk`. The changelog's
  Build link and `CLAUDE.md`'s rules assume `main`; the owner decides when to make it from this branch.
- **Next: 0.2.0, the scanner** (`docs/PLAN.md`, section 3): browse per level band, cheapest first, and a Deals window.
  The game checks in `docs/PLAN.md`, section 9 (does the level filter mean required level? does one browse row cover
  every suffix?) are best done before or alongside it.
- The disenchant table is the guides'. TSM's Forever odds agree (within 1% on one item). Measured results replace it in
  0.4.0.
