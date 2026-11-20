# Test Rules

- Organize executable scenarios in `campaign/`, `battle/`, `utils/` and `journey/`.
  One `.tscn` runs one named story and can be launched directly with Godot.
  Keep related save/JSON/migration utility checks together in `utils/save_utils.gd`,
  not a separate script and scene for every invalid field or format.
- Name a test after observable behavior, not an implementation class. State the
  starting situation, perform the action, and assert its specific outcome.
- Campaign and journey tests use real map/shop/dialog controls. Battle scenarios
  use real answer and skill controls and wait for the actual presenter to finish.
  Do not call private handlers or fabricate presentation-completion signals.
- Fixtures may prepare money, ownership, progression and small battle resources
  before the story begins. Do not edit health, charges or victory state to skip
  the actions that the story is supposed to prove.
- Utility tests use explicit inputs and independently specified expected values.
  Keep UI, catalog enumeration and balance simulations out of these tests.
- Use representative items, skills and enemies. Do not enumerate all catalog
  entries, loadouts or equipment combinations. Do not recreate removed runtime
  APIs just to keep old tests compiling.
- Share only launch safety, cleanup and concrete fixture/actions. Do not build a
  test discovery framework, suite registry or mandatory Python game-test runner.
- Run the affected scenario first. Broader diagnostics are an explicit final
  verification, not a prerequisite for launching an individual test.
- Every automated Godot launch includes `-- --test-profile`. Refuse to run a
  scenario without it; never read or modify the real player's save.
- Persistence scenarios choose a new isolated fixture path before enabling
  writes, disable saving before cleanup, and delete only their own fixture files.
- Every scenario has a bounded wait, a clear PASS/FAIL result and a nonzero exit
  code on failure. Zero assertions is not a passing test. Inspect engine logs as
  well as exit codes; normal runs must have no warnings, errors or shutdown leaks.
- Keep screenshots and logs under ignored `releases/ui-review/`. Run graphical
  checks for UI stories; headless success alone does not verify appearance.
- Keep static repository/audio checks separate from game stories. Update their
  structural expectations when intentionally changing test layout, not to hide
  gameplay failures.
