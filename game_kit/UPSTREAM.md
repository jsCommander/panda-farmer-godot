# Upstream

Reusable base classes, audio pooling and logging are taken from
https://github.com/jsCommander/ld-59 at `3753e2a` (`origin/main`, 2026-11-13).
Only the modules used by this prototype are included. Dependencies go from
game code to `game_kit`, never the reverse. There is deliberately no global
game/scene manager; each level owns its orchestration and disposable battle state.

`DialogManager.close_dialog()` routes explicit cancellation through the current
`BaseDialog` and the existing pause/focus/cleanup path. The kit remains unaware
of battle states or dialog-specific choices.

`camera/camera_man.gd` is the same upstream CameraMan, adapted to typed project
conventions and safe interpolation. The map uses arrive/idle with one fixed
offset: the camera heads straight to the selected level independently of panda
travel. Input browsing belongs to the game-side MapCamera extension.

The logger reads the `debug/logs/enabled` project setting instead of a
static variable. The game sets its default in `project.godot`; the kit defaults
to `true` when the setting is absent. `Log.set_debug_enabled()` temporarily
overrides it in memory without saving, and `Log.is_debug_enabled()` reads it.
Godot 4.7 retains static-variable scripts at shutdown even with `@static_unload`;
this avoids leaking the logger script and its native base class without muting
engine warnings or changing the logging methods.

`BaseSignalBus._get_debug_signals()` is a typed tracing hook. Its default still
discovers all custom signals; the game override explicitly lists its events for
the existing tracer, keeping external signal usage visible to GDScript analysis
without disabling unused-signal diagnostics.
