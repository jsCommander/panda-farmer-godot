# Test Rules

- Keep game scenarios, fixtures and offline content checks in `tests/game/`.
  Keep build, signing, packaging and publishing checks in `tests/build/`.
  Game-only runs must not invoke build/publishing integration tests.
- Organize executable game scenarios in `game/campaign/`,
  `game/battle/`, `game/presentation/`, `game/utils/` and `game/journey/`.
  Group related checks in one directly runnable `.tscn`; recreate levels and
  reset fixture state between independent cases, not the Godot process.
  Keep related save/JSON/migration utility checks together in `game/utils/save_utils.gd`,
  not a separate script and scene for every invalid field or format.
- Name a test after observable behavior, not an implementation class. State the
  starting situation, perform the action, and assert its specific outcome.
- Every test and assertion must protect an identifiable player-facing outcome or
  a necessary safety contract, such as save integrity or loadable content. If no
  meaningful user failure can be named, omit the check. Adding tests is not a goal.
- Do not freeze catalog inventories, per-archetype counts, current balance values,
  display names, renamed files, asset basenames or complete descriptive prose.
  A content addition, rename or retuning must not break unrelated behavior tests.
- Use explicit small fixtures for shared mechanics. Numeric expectations must
  follow those inputs and a supported rule or boundary, not copy today's catalog.
  Keep exact values where they prove the rule, such as damage rounding, money
  charged or the agreed stat-inheritance percentage; do not snapshot whole tables.
- UI tests check selection, readable and reachable information, concealment and
  the result of real controls. Do not prescribe internal scenes, hidden-status
  representation or literal copy unless that specific formatting is the behavior.
- Campaign and journey tests use real map/shop/dialog controls. Battle UI scenarios
  use real answer and skill controls and wait for the level's event playback to finish.
  Do not call private handlers or fabricate presentation-completion signals.
- Simulation-only battle scenarios use explicit combat resources and public
  `execute_turn()` calls without a level, learning questions, UI or animations.
  Assert independently specified state and playback events; never mutate live
  combat state to prepare the action being tested.
- Fixtures may prepare money, ownership, progression and small battle resources
  before the story begins. Do not edit health, charges or victory state to skip
  the actions that the story is supposed to prove.
- Use one short wave for rewards, unlocks, purchases and learning-history checks.
  Use multiple waves only to test wave transitions or boss phases; do not replay
  full authored encounters as setup or duplicate a complete victory for related assertions.
- Utility tests use explicit inputs and independently specified expected values.
  Keep UI, catalog enumeration and balance simulations out of these tests.
- Write one representative case per mechanic, not one case per item, skill,
  creature or zone. A case may assert all consequences of that mechanic.
  Add another case only for a different outcome or boundary, such as rejection,
  death, expiration or a different carrying mode; a new content ID is not one.
- Test each distinct purchase flow with one representative content choice, not
  every pet or reward. Set ownership and equipment in the fixture when testing
  stats, summoning, evolution or effects; do not replay a purchase as their setup.
- Do not enumerate catalog entries, dress the panda in every outfit, grow every
  pet or defeat every zone's boss to retest shared behavior. Keep cross-resource
  catalog rules, rarity budgets, economy audits and source artwork checks in
  Python under `game/content/`; they must not launch Godot. Godot scenarios test
  mechanics on small explicit fixtures, not the catalog or balance.
  Content tests own authored Resource validation;
  runtime loading only enforces registry identity and loading invariants.
  Do not repeat catalog validation in gameplay fixtures. Keep balance/loadout sweeps out of
  regression scenes; run requested balance experiments separately under ignored `temp/`.
- Do not recreate removed runtime APIs just to keep old tests compiling.
- Use the scene-based `TestSuite` from `game_kit/components/testing/` for
  `describe` / `it`, assertions, reporting, filtering and real-time deadlines.
  Keep it independent of game data and autoloads. Compose game preparation,
  actions and cleanup in `tests/game/support/`, not in the kit runner.
- One `it` is one independently runnable behavior, not one assertion or button
  click. Write its arrange/action/assert code directly in the `it` block, not in
  a separate `_check_*` scenario method. Extract only reusable actions and checks.
  Keep preparation inside the selected test or its hooks. Report tests
  and assertions separately; keep layout/particles in `game/presentation/` and
  authored artwork mappings in `game/content/`, not as repeated battle stories.
- Do not add automatic Godot-scene discovery, a separate suite registry or a
  mandatory Python game-test runner. Scenes must remain directly runnable.
  The optional wrapper's explicit `--all` aggregate contains only user stories.
- The wrapper runs only requested checks: no selection shows help, `--check`
  runs offline Python checks, `--scene` selects scenes, and `--test` selects exact
  independent stories. Import is explicit, never a hidden prerequisite.
- Ordinary `*_test.py` discovery must not start Godot. Keep engine-only harness
  checks under explicit `*_check.py` commands. Check authored Resource fields,
  references and source artwork in Python where no engine behavior is involved;
  do not port gameplay calculations just to test a Python copy.
- Run the affected scenario first. Broader user-story diagnostics require an
  explicit request, not a prerequisite or an automatic final step after every edit.
- Run automated stories at the fixture's accelerated speed by default. Keep
  real input, event playback and assertions intact; do not skip mechanics to
  shorten a run. `--normal-speed` is an optional debugging aid.
- Every automated Godot launch includes `-- --test-profile`. Refuse to run a
  scenario without it; never read or modify the real player's save.
- Persistence scenarios choose a new isolated fixture path before enabling
  writes, disable saving before cleanup, and delete only their own fixture files.
- Every scenario has a bounded wait, a clear PASS/FAIL result and a nonzero exit
  code on failure. Zero assertions is not a passing test. Inspect engine logs as
  well as exit codes; normal runs must have no warnings, errors or shutdown leaks.
- Treat assertions from content loading or internal contracts as test failures;
  never mute them or replace them with log-only checks to keep a scenario running.
- Run intentional assertion-failure fixtures in separate processes and check the
  specific assertion and failed scenario. Do not mix expected crashes into clean
  gameplay runs or duplicate content validation in runtime test helpers.
- Keep screenshots and logs under ignored `temp/ui-review/`. Run graphical
  checks for UI stories; headless success alone does not verify appearance.
- Keep audio asset checks separate from game stories. Update their
  structural expectations when intentionally changing test layout, not to hide
  gameplay failures.
