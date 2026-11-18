# Godot Game Development Rules

Ported from `game-teamlead/CLAUDE.md` (the same rules are used in
`game-sandbox` and `ld60 - ai slop td`). This is the shared source of project
instructions for coding agents; `CLAUDE.md` is a relative symlink to this file.

## Use the Game Kit

- Check `game_kit/` before building anything from scratch. Game code depends on
  the kit, never the reverse. Keep the kit game-agnostic.
- Reuse the existing dialog, audio, data-registry and signal-bus infrastructure.
  Do not build parallel managers or add an autoload for scene-local behavior.
- `game_kit/UPSTREAM.md` records the upstream origin of the adapted kit.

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
- Dev-console flow: `BaseLevel` handles tilde and emits
  `SB.dev_console_requested`; the level opens a `BaseDialog` through its existing
  `DialogManager`. Buttons emit `SB.execute_dev_console_command(command)`;
  `PD` handles profile commands and reports completion through `SB`.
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

## Use Unique Names and Typed Cached References

- Mark referenced nodes `unique_name_in_owner = true` in the scene that owns them.
- Cache intra-scene references in explicitly typed `@onready` fields:

  ```gdscript
  # --- @onready ---

  @onready var close_button: Button = %CloseButton
  @onready var title_label: Label = %Title

  # --- Lifecycle ---

  func _ready() -> void:
      close_button.pressed.connect(_on_close_pressed)
  ```

- Use those fields in methods, not repeated `%CloseButton`, `$Deep/Path`,
  `get_node()` or `find_child()` lookups. The field is the scene-reference contract.
- `%Name` only works inside its owning scene. Cross-scene code uses the child
  component's typed public API or signals, never its private scene tree.
- Give repeated dynamically instantiated UI elements a small script with typed
  cached references and a public `configure()`/update API. The parent must not
  fetch their internal labels/images with string paths.
- Editor-time `@tool` code may run before `@onready`; guard cached references
  with `is_instance_valid()` rather than looking them up in every redraw.
- Tests may deliberately inspect instantiated fixture internals with `get_node()`
  to assert layout/concealment. This exception is for assertions, not runtime code.

## Type Everything

- Explicit types on variables, constants, arguments, return values and collections.
- Prefer `Array[SkillData]`/`Dictionary[String, SkillData]` to untyped collections.
  A heterogeneous save/JSON dictionary legitimately uses `Dictionary`/`Variant`.
- Keep existing public APIs, save compatibility and typed component boundaries.

## Script Section Order

Every GDScript follows this order. Omit empty sections; label every present
section with the exact comment header. Keep declaration/initializer order within
a section stable when refactoring.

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

Lifecycle methods are engine callbacks (`_ready`, `_input`, `_process`, etc.).
Signal handlers use `_on_*`. Public methods have no leading underscore; other
internal methods belong in Private. Resource property setters stay with their
declarations.

## Logging and Physics Contracts

- Use `Log.log_info`, `log_debug`, `log_warn`, `log_error` for important events,
  not per-frame spam. Test runners may print their reports.
- Physics layers/masks and capability components define interactions. Do not
  branch on every concrete entity type to grant an ability.

## Project Layout and Ownership

```text
game_kit/    reusable, game-agnostic infrastructure
autoloads/   SB events, DR content, SD saves/settings, PD profile, AM audio
components/  game runtime models, composed entities, UI and effects
levels/      scene assembly and thin map/battle orchestration
game_data/   Resource schemas and .tres content
globals/     stateless helpers and shared constants
resources/   reusable themes, fonts and styles
assets/      artwork and audio
tests/       isolated logic/UI/regression runners
```

- Map and battle must still run independently with F6. Do not add a mandatory
  bootstrap scene or GameManager.
- Preserve handmade art, Inter/Caveat, learning content, combat balance, authored
  islands/markers/routes, normal purchases/progression and approved UI geometry.
- Gameplay/UI icons and particle textures use generated PNG artwork. Do not add
  new SVG artwork. Use `scripts/art/openai_image.py`
  with the approved style references for missing art; do not hand-author SVG
  substitutes or rasterize them and call that generation. Preserve original
  user-authored artwork, including the existing application icon.
- Dev-console entry and command execution must both reject exported debug and
  release templates. Only editor-runtime testing may enable them.
- Do not overwrite unfamiliar user changes or copy another project's game logic.

## Verification and Save Safety

- Every automated Godot game/test launch uses `-- --test-profile`. Do not read,
  write, delete or reset the user's real `user://` progress during verification.
- Persistence checks explicitly select a new isolated fixture path before enabling
  writes, restore the disabled-save boundary afterwards, and clean up only those
  fixtures.
- Keep screenshots/logs under ignored `releases/ui-review/`; do not modify the
  existing running editor/game, release APKs or export settings for a UI refactor.
- Run `python3 tests/project_conventions_test.py`, headless import, relevant test scenes and
  graphical UI checks. Check the actual logs, not only process exit codes.
- Run `python3 tests/godot_diagnostics_test.py`: normal import, map/battle startup
  and UI/navigation regressions must have zero warnings, errors or shutdown leaks.
  Fix their causes; do not mute diagnostics or add blanket allowlists. Negative
  failure-path fixtures and documented pre-existing balance failures are checked
  separately, not treated as clean normal launches.
- Do not weaken failing tests to hide regressions. Document pre-existing failures
  separately and report exactly what was and was not verified.
