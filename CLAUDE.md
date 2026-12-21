# Biome Trinkets

WoW Forever addon: a raid card with the next bosses and the trinkets to wear, and marks on items whose biome, place or
creature bonus is active. See `README.md` for the layout.

Read before changing anything:

- `docs/learnings.md`: client limits, data sources, the trinket menu's hook points, pitfalls
- `docs/extending.md`: the steps for new zones, items, sets, creature kinds and raids
- `docs/raids.md`: each raid's bosses, kinds, subzones, routes and where each fact comes from

## Rules

- The lists come from the game's data tables, not from guide sites or memory. Check with `tools\audit_db.py`.
  Boss kinds are their creatures' types: check with `tools\boss_kinds.py`.
- Never edit `Areas.lua` by hand. Run `tools\gen_areas.py`.
- After any change, from the project root (Python 3 with `lupa`):

      python tools\test.py
      python tools\mutate.py

  After a change to `Data.lua`, also `python tools\audit_db.py <folder with the tables>`; after one to `RAIDS`,
  also `python tools\boss_kinds.py --wowhead`.
- A new behaviour gets a check in `tools\test.lua` and a break in `tools\mutate.py` that the check catches.
- Offline checks prove the logic, not the game. Say which was done. Record what is seen in game in
  `docs/learnings.md` the same day.
- Anything read from the client may be a secret value. Pass it through `Plain()` before looking at it.
- Do not edit the trinket menu addon's files, or anything under the game's `WTF` folder while the client runs.
- Committed docs do not name addons we do not own. Notes about them go in `docs/local/` (not committed).
- Installing means copying `addon\BiomeTrinkets` into the game's `Interface\AddOns`. A changed file list in the
  `.toc` needs a full client restart.
- This machine's paths and account names are kept outside the repository (in the development folder's
  `LOCAL.md`, when you have one). Never write a user folder or an account name into a committed file.
- Read `docs/local/` when it exists.

## Commits and releases

Merging to `main` releases automatically (`.github/workflows/release.yml`, semantic-release). The commit
messages decide the version, so they follow Conventional Commits:

| Message starts with | Release |
|---|---|
| `fix:` | patch (1.3.0 → 1.3.1) |
| `feat:` | minor (1.3.0 → 1.4.0) |
| `feat!:` or a `BREAKING CHANGE:` footer | major (1.3.0 → 2.0.0) |
| `docs:` `test:` `ci:` `chore:` `refactor:` | none |

- Work on a branch and open a pull request: the tests run there. Never commit straight to `main`.
- Never edit `## Version` in the `.toc`, tag, or create a release by hand: the action does all three.
- CurseForge gets a release only on demand, when the user asks: Actions, Release, Run workflow on `main`, or
  `gh workflow run release.yml -f curseforge=upload -f since=<version CurseForge has now>`. It sends the latest
  release's zip; the changelog covers everything after `since`. `curseforge=check` only tests the token.
  (`tools/upload_curseforge.py`; project in the `.toc`'s `X-Curse-Project-ID`; token in the `CF_API_KEY` secret.)
- New data from a game update (zones, items, sets, kinds) is a `feat:`. A wrong entry corrected is a `fix:`.
