# Upstream

Reusable base classes, audio pooling and logging are taken from
https://github.com/jsCommander/ld-59 at `3753e2a` (`origin/main`, 2026-11-13).
Only the modules used by this prototype are included. Dependencies go from
game code to `game_kit`, never the reverse. There is deliberately no global
game/scene manager; each level owns its controller and disposable battle state.
