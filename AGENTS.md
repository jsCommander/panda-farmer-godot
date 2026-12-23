# Project Rules

## Use the Game Kit

- Check `game_kit/` before building anything from scratch. Game code depends on
  the kit, never the reverse. Keep the kit game-agnostic.
- Reuse the existing dialog, audio, data-registry and signal-bus infrastructure.
  Do not build parallel managers or add an autoload for scene-local behavior.

## Design UI Around the Player

- Start with what the player needs to know or do on this screen. Show only
  information that helps them decide, act, or understand the result. Say it once,
  in plain player-facing language.
- Make the main action easy to spot. State what a destructive action replaces
  before asking for confirmation. Show errors next to the action and explain
  what the player can do next.
- Use buttons for in-game navigation and actions. Put Back in the bottom
  action row.
- Reuse the shared UI kit and theme. Use `ItemList` for a visible list and
  `OptionButton` for a compact single choice; keep new reusable controls in the
  kit. Check changed screens in-game with the `stop-ui-slop` review criteria.

## Find Everything Through Groups

- Find independent entities through groups, not autoload-held node references
  or manual wiring. Entities self-connect or gracefully idle without a target.
- Autoloads are for cross-cutting services and persistent values, not references
  to players, levels or dialogs.
- Spawn independent dynamic entities/effects under the level found through the
  `"level"` group, not under a spawner whose death would delete them. UI rows and
  rig-owned visual parts belong to their owning component instead.

## Composition Over Inheritance

- Assemble entities from small, self-contained child scenes. Each component
  does one thing and knows as little as possible about its host.
- Prefer composition to new inheritance trees. The existing shallow
  `BaseLevel`, `BaseDialog` and kit extension contracts remain the shared entry
  points; do not duplicate their orchestration.

## Emit Up, Call Down

- Children emit signals; parents connect and react. Siblings do not reach into
  each other's internals. A common ancestor mediates.
- Cross-system events go through `SB`. UI requests an action; the system owning
  the state validates and performs it. Never mutate the profile in a dialog.
- Route dev-console requests from `BaseLevel` through `SB.dev_console_requested`.
  Open the console as a `BaseDialog` through the level's `DialogManager`.
  Send commands through `SB.execute_dev_console_command(command)`; let `PD`
  execute them and report completion through `SB`.
- Keep modal pause, focus, duplicate-open and cleanup behavior in `DialogManager`.
  Do not reimplement these in a separate overlay/autoload.

## Separate Logic from Data

- One scene, many `.tres` Resource variants. Resource schemas and instances live
  together in `game_data/`, grouped by domain, not by file extension.
- New creature, skill or item variants are data, not a new scene/script per type.
- Shared external Resources are immutable content. Put live state in separate
  runtime objects; explicitly duplicate mutable resources before changing them.
- Keep pure calculations and text formatting in stateless `globals/` helpers.
  Pass their inputs explicitly; they must not read `PD`, `SD`, `DR`, `SB` or `AM`.
- Put shared enums and constants in `Constants`. Visual styling belongs to
  reusable themes/resources, not duplicated style construction in each dialog.
- Keep skill and pet descriptions short and in plain language: their character
  and what they do. Put percentages, formulas, durations and other mechanical
  rules in structured effect details, not narrative descriptions.

## Use Unique Names and Typed Cached References

- Mark referenced nodes `unique_name_in_owner = true` in the scene that owns them.
- Cache intra-scene references in explicitly typed `@onready` fields, for example
  `@onready var close_button: Button = %CloseButton`.
- Use those fields in methods, not repeated `%CloseButton`, `$Deep/Path`,
  `get_node()` or `find_child()` lookups.
- Use `%Name` only inside its owning scene. Access child components through
  their typed public API or signals, never their private scene tree.
- Give repeated dynamically instantiated UI elements a small script with typed
  cached references and a public `configure()`/update API. The parent must not
  fetch their internal labels/images with string paths.
- Editor-time `@tool` code may run before `@onready`; guard cached references
  with `is_instance_valid()` rather than looking them up in every redraw.
- Tests may deliberately inspect instantiated fixture internals with `get_node()`
  to assert layout/concealment. This exception is for assertions, not runtime code.

## Type Everything

- Declare explicit types on variables, constants, arguments, return values and collections.
- Use `enum` for closed sets of internal states, kinds and groups; do not model
  them with `StringName` or `String` tags. Keep names required by Godot APIs,
  the AppShell–game contract and persistent content IDs in their existing formats.
- Prefer `Array[SkillData]`/`Dictionary[String, SkillData]` to untyped collections.
  A heterogeneous save/JSON dictionary legitimately uses `Dictionary`/`Variant`.
- Keep existing public APIs, save compatibility and typed component boundaries.

## Script Section Order

Use this section order in every GDScript. Omit empty sections and use the exact
headers below. Preserve declaration/initializer order within each section when refactoring.

```gdscript
# --- Enums ---
# --- Constants ---
# --- Signals ---
# --- Exports ---
# --- @onready ---
# --- State ---
# --- Lifecycle ---
# --- Handlers ---
# --- Public ---
# --- Private ---
```

- Put engine callbacks (`_ready`, `_input`, `_process`, etc.) in Lifecycle.
- Name signal handlers `_on_*` and put them in Handlers.
- Use no leading underscore for public methods; put other internal methods in Private.
- Keep resource property setters with their declarations.

## Logging and Physics Contracts

- Use `Log.log_info`, `log_debug`, `log_warn`, `log_error` for important events,
  not per-frame spam. Test runners may print their reports.
- Physics layers/masks and capability components define interactions. Do not
  branch on every concrete entity type to grant an ability.

## Validation and Assertions

- Validate only a concrete data contract or invariant. Do not add speculative
  checks, validation-only factories or fallback paths for impossible internal states.
- Check authored content only in offline Python tests under `tests/game/content/`.
  Do not add `validate()` methods to runtime Resources, scan authored questions or
  answers for errors in gameplay, or duplicate content-test rules at battle startup.
- Broken internal call/lifecycle contracts must fail with `assert` and an actionable
  condition. Do not log and continue, silently return or substitute defaults for
  impossible internal states. These assertions are not authored-content audits.
- Check each contract at its owning boundary. `DR` loads and indexes Resources;
  it only checks loading and registry identity invariants. Tests in
  `tests/game/content/` validate authored Resource rules and catalog consistency;
  battles, pickers and UI must not revalidate the same content.
- Share stat/effect tariffs between game code and offline budget audits. Test
  runtime purchase-price calculations as mechanics on explicit fixtures; audit
  authored budgets and economy in Python without launching Godot, not in gameplay code.
  Filter skill choices by slot category in the catalog; do not recheck that
  compatibility in purchase/equip handlers or battle startup. Keep save
  reconciliation at the persistence boundary.
- Keep required initialization and state changes outside `assert` expressions:
  Godot removes assertions in release builds. Check content in development/tests
  before shipping; do not rely on release assertions to enforce gameplay rules.
- Corrupt saves, filesystem failures and ordinary rejected player actions are
  recoverable boundary conditions, not internal invariants. Handle them explicitly
  at their owner; do not turn them into assertions or duplicate their checks elsewhere.

## Project Layout and Ownership

Place files according to their responsibility:

```text
game_kit/    reusable, game-agnostic infrastructure
autoloads/   SB events, DR content, SD saves/settings, PD player/campaign state, AM audio
components/  game runtime models, composed entities, UI and effects
levels/      scene assembly and thin map/battle orchestration
game_data/   Resource schemas and .tres content
globals/     stateless helpers and shared constants
resources/   reusable themes, fonts and styles
assets/      artwork and audio
scripts/     reusable artwork, music and build tools
tests/       isolated game regressions and build/publishing checks
```

- Keep game UI components under `components/ui/` and reusable kit UI under
  `game_kit/components/ui/`. Prefix their scene and script filenames with `ui_`;
  move script `.uid` sidecars with them without changing the UID.
- Keep map and battle runnable independently with F6. Do not add a mandatory
  bootstrap scene or GameManager.
- Preserve handmade art, Inter/Caveat, learning content, combat balance, authored
  islands/markers/routes, normal purchases/progression and approved UI geometry.
- Gameplay/UI icons and particle textures use generated PNG artwork. Do not add
  new SVG artwork. Use `scripts/art/openai_image.py`
  with the approved style references for missing art; do not hand-author SVG
  substitutes or rasterize them and call that generation. Preserve original
  user-authored artwork, including the existing application icon.
- Use a clear three-quarter view for new creature sprites (including every
  boss, pet and defeated form) and worn equipment art. Enemies face screen
  left; pets face screen right; equipment follows the panda rig. Include an
  approved pose reference and check the rendered result for a visible front
  and near side before accepting it. When both eyes are expected, the farther
  one should be visibly foreshortened. Reject profiles and straight-on views.
- Draw headwear as a front overlay on the panda rig. Hide the rear rim,
  underside, and any strap segment that the panda's head would cover. Check
  the equipped sprite on the rig before accepting it.
- Use the original user-drawn artwork as the primary visual reference when
  generating creatures. For revisions, also attach the approved design to
  preserve its silhouette and character. Describe any real-animal features
  in the prompt rather than attaching wildlife photos.
- Dev-console entry and command execution must both reject exported debug and
  release templates. Only editor-runtime testing may enable them.
- Do not overwrite unfamiliar user changes or copy another project's game logic.

## Battle Music

- Before composing, arranging, mixing or reviewing battle music, read
  [the composition guide](assets/audio/music/raw/AGENTS.md). Preserve the
  approved musical direction when feedback targets one part.
- Keep runtime tracks in `assets/audio/music/` and editable projects, reference
  recordings and shared samples in `assets/audio/music/raw/` under `.gdignore`.
  Never overwrite a shared sample to change one track. Keep previews out of game assets.
- Set `battle_music_path` on each `CampaignLevelData`. Load only the selected track
  with the arena; never preload the soundtrack in the audio manager.

## Documentation

- Write documentation as the canonical specification of game rules, architecture,
  data contracts and supported usage. Keep each rule in one authoritative section.
- Do not add work diaries, change histories, test results, run reports, progress
  entries or descriptions of past implementations.
- Do not include task context, machine-specific paths, local environment state
  or verification evidence in documentation.
- Replace outdated explanations in place; do not append before/after comparisons.
- Keep Markdown documentation in `docs/`, except the music guide in
  `assets/audio/music/raw/AGENTS.md`. The only root Markdown files are
  `README.md` and `AGENTS.md`; do not create nested READMEs or duplicate instruction files.
- Keep `README.md` to a short project description and documentation links.
- Put only actionable project rules in `AGENTS.md`, without origin stories or commentary.
- Report work and verification in the task response; keep evidence under ignored
  `temp/ui-review/`.
- Do not commit review sites, alternate previews, generation reports or editor backups.
  Keep only reusable tools in `scripts/`. Write one-off generators, migrations,
  review scripts, tool output and publication workspaces under ignored `temp/`,
  with a `.gdignore` marker to exclude them from Godot.
  Reserve `releases/` for distributable builds and their signatures/checksums.

## Verification and Save Safety

- Every automated Godot game/test launch uses `-- --test-profile`. Do not read,
  write, delete or reset the user's real `user://` progress during verification.
- Persistence checks explicitly select a new isolated fixture path before enabling
  writes, restore the disabled-save boundary afterwards, and clean up only those
  fixtures.
- Keep screenshots/logs under ignored `temp/ui-review/`; do not modify the
  existing running editor/game, release APKs or export settings for a UI refactor.
- Run checks relevant to the change, not the entire suite after every edit.
  Use `python3 tests/game/godot_diagnostics_test.py --check <name>` for offline
  Resource/file checks, `--scene <path> --test '<exact name>'` for one user story,
  and explicit `--import` when import needs verification. Run graphical checks
  for changed UI. Inspect actual logs, not only process exit codes.
- Godot regression runs cover user actions and visible outcomes. Keep catalog
  enumeration and pure utility checks out of the user-story aggregate; use
  Python for authored data/files without duplicating GDScript gameplay algorithms.
  Engine-dependent technical suites require explicit selection. Use `--all` only
  when a broad user-story verification is requested, never as an implicit default.
- Normal import, map/battle startup and UI/navigation regressions must have zero
  warnings, errors or shutdown leaks. Fix their causes; do not mute diagnostics
  or add blanket allowlists. Negative failure-path fixtures and pre-existing
  balance failures are checked
  separately, not treated as clean normal launches.
- Do not weaken failing tests to hide regressions. Report pre-existing failures
  separately in the task response, including exactly what was and was not verified.
