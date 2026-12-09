# Notes for Claude sessions

## This repository is retired: do not change anything here

The owner's instruction of 2026-12-09: "mark the old repo as antiquated and put a note not to update / add anything
there, all work is now in item sniper."

Disenchant Flips was folded into Item Sniper (`usshadowop/item_sniper`) as its Enchant feature in Item Sniper 1.134.0.
This repository stays at Disenchant Flips 0.10.0, for the record and for going back.

- **Do not add or change anything here:** no features, fixes, tests, versions or documents, and no new branches of
  work. That holds for requests about disenchanting, the Enchant window or "the enchant addon" too: they mean Item
  Sniper's Enchant feature now.
- **If a session is opened on this repository and asked for work,** do it in `usshadowop/item_sniper` (add that
  repository to the session, or ask the owner to open the session there) and tell the owner you did. Start from that
  repository's `CLAUDE.md` and `docs/HANDOFF.md`.
- **The one exception** is a change the owner asks for in this repository by name.
- Reading it is fine: the plan, the owner's decisions and the history here explain why the Enchant feature is built
  the way it is.

Everything below is kept as it was written, for the record. It describes how work was done here while there was work.

Disenchant Flips is a World of Warcraft: Forever addon that finds weapons and armor on the auction house worth more
disenchanted than they cost, and (in later versions) buys and disenchants them. It is the owner's second addon; the
first, Item Sniper (`usshadowop/item_sniper`, private), is where the way of working below comes from. It was called
Enchant Helper (folder `EnchantHelper`, command `/eh`) until 0.3.0; the repository is still `usshadowop/enchant_helper`.

Read first:
- `docs/PLAN.md`: the plan, the owner's decisions, and what to check in the game.
- `docs/CODE-OVERVIEW.md`: the map of the code (files, saved data, main flows).
- `docs/HANDOFF.md`: where the last chat left off: what it shipped, what is not tested in game yet, open threads. A chat
  that ends a stretch of work brings it up to date.
- `docs/WOW-ADDON-QUICKSTART.md`: what is known about the client (restricted calls, the auction house gate, items,
  tooltips, chat), copied from Item Sniper. The owner updates it there; copy the newest when asked.

## Always work on the latest code

Several chats may work on this repo, each on its own `claude/...` branch. Before you read code to answer a question,
investigate a bug, plan a change, run the tests or build the zip, bring your branch up to the newest `main`:

1. `git fetch origin main`
2. If `origin/main` is not an ancestor of `HEAD`: fast-forward (`git merge --ff-only origin/main`) when your branch has
   no commits of its own, otherwise `git rebase origin/main`.
3. Check: `git log -1 --oneline` and the `## Version:` in `DisenchantFlips/DisenchantFlips.toc` match the newest `main`.

When you tell the owner what you looked at, name the version.

## Keep `main` in sync

`main` is the shared line every chat starts from, so it must hold every finished commit. After every commit you push
to your session branch:

1. `git fetch origin main`
2. If `origin/main` is not an ancestor of your `HEAD` (another chat moved it): `git rebase origin/main`, run the tests
   again, then push your branch (`--force-with-lease` is fine on your own session branch).
3. Fast-forward `main`: `git push origin HEAD:main`.

Never force-push `main` and never merge over someone else's commits. If the push to `main` is rejected, another chat
moved it in the meantime: start again from step 1.

(There is no `main` yet: the work is on `claude/enchanting-addon-quickstart-ppo2fk`. Until the owner has `main` made
from it, ask before pushing to any branch but your own.)

## Versions and changelog

The owner rolls back by version number, so every change to the addon gets one.

A commit that changes anything under `DisenchantFlips/`:

1. Raises `## Version:` in `DisenchantFlips/DisenchantFlips.toc` (`MAJOR.MINOR.PATCH`): PATCH for a fix that adds nothing,
   MINOR for a new feature, option or changed behaviour, MAJOR only when saved settings stop working with older builds.
2. Adds an entry for that version to `CHANGELOG.md`, above the previous one, written for the owner in plain words: what
   changed, what to watch for, what was not tested in game, whether saved settings changed.
3. Starts its commit subject with the version: `v0.4.0: ...`.

Each entry has a `Build:` line with the commit it was built from and the zip link for that commit; that is what the
owner downloads to go back. Tags are not used: these sessions may not push them. A commit cannot name its own hash, so
the newest entry's line reads `Build: newest on main` with the `archive/refs/heads/main.zip` link, and whoever adds the
next entry first replaces the line of the entry below with the fixed one: the hash from
`git log -1 --format=%H origin/main -- DisenchantFlips/DisenchantFlips.toc` and
`https://github.com/usshadowop/enchant_helper/archive/<hash>.zip`. The tests fail when an entry other than the newest
has no hash.

If a rebase onto `origin/main` conflicts in the `.toc` or in `CHANGELOG.md`, another chat took the number: keep its
entry, give yours the next number.

A change that adds or removes a file or a saved table, or changes a main flow (prices, values, buying, disenchanting),
updates `docs/CODE-OVERVIEW.md` in the same commit.

Commits that touch only tests or documentation keep the version. `python3 tests/run.py` fails when `DisenchantFlips/`
differs from `origin/main` without a higher version, and when the `.toc` and the newest changelog entry disagree.

The zip for the owner: `git archive --format=zip -o DisenchantFlips.zip HEAD DisenchantFlips CHANGELOG.md`.

## Owner's standing rules

- **This game is World of Warcraft: Forever, not WoW Classic.** (Interface 16001, the `_forever_` folder, the modern
  `C_AuctionHouse` API.) Its items are vanilla-era, but it is not Classic, Classic Era, Season of Discovery or any other
  Classic flavour. Do not search for, read, cite or reason from Classic documentation, Classic forum posts, Classic addon
  guides or TradeSkillMaster's Classic data, and never present them as how this game works. Go by this repo's code and
  docs, the `forever` branch of `Gethe/wow-ui-source`, Forever-specific sources (Wowhead's `/forever/` pages, Forever
  guides), and what the owner reports from the game. When outside material is the only source, name it as general and
  unchecked for Forever.
- **Never use the whisper / "pst" sound (`SOUNDKIT.TELL_MESSAGE`) for anything.** It makes the owner think a whisper came
  in. The tests fail if any addon file names it.
- **Live auction house data beats TradeSkillMaster's.** TSM's figures are always older than a fresh reading. Prices come
  from the auction house itself (a few minutes of scanning first: the warm-up); TSM only fills a gap (a material never
  read, an item the disenchant table has no row for), and is marked as TSM's wherever it shows.
- **Disenchant Flips runs by itself**, not at the same time as Item Sniper (the owner's choice). It still asks the game's
  request gate before every auction house request.

## Tests

`python3 tests/run.py` runs the headless suite under Lua 5.1 (needs `lua5.1` on PATH or `pip install lupa`). Run it
before every push. `tests/wow_stub.lua` is the fake client, copied from Item Sniper; additions for this addon are marked
"(DF)". When the game disagrees with the stub, the game wins: fix the stub to match.
