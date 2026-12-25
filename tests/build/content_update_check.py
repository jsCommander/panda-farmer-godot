"""Run explicitly with the path to a Game Content export after Godot import."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from scripts import game_content


class Releases(BaseHTTPRequestHandler):
    manifest: dict
    offline = False
    requests = 0

    def do_GET(self) -> None:
        Releases.requests += 1
        if self.path.startswith("/latest/download/"):
            self.send_response(302)
            self.send_header("Location", f"http://127.0.0.1:{self.server.server_port}/latest.json?token=private-test-value")
            self.end_headers()
            return
        body = json.dumps(self.manifest).encode() if "latest.json" in self.path else b"broken"
        self.send_response(503 if self.offline else 200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def check(work: Path, pack: Path, url: str) -> None:
    shell = work / "shell"
    base = dict(revision=1, size=pack.stat().st_size, sha256=game_content.sha256(pack))
    Releases.manifest = dict(channel=game_content.CHANNEL, revision=1, base=base, patch=None)
    with patch.object(game_content, "RELEASES_URL", url), \
            patch.object(game_content, "latest_manifest", return_value=Releases.manifest), \
            patch.object(game_content, "download_base", lambda _, target: shutil.copyfile(pack, target)):
        game_content.prepare_shell(ROOT, shell)
    imported = shell / ".godot/imported"
    imported.mkdir(parents=True)
    for font in (ROOT / ".godot/imported").glob("*.fontdata"):
        shutil.copyfile(font, imported / font.name)
    project = shell / "project.godot"
    project.write_text(project.read_text().replace("logs/enabled=false", "logs/enabled=true")
                       .replace("[autoload]", '[autoload]\nProbe="*res://probe.gd"'))
    scene = shell / "components/ui/app_shell/ui_game_app_shell.tscn"
    scene.write_text(scene.read_text().replace('script = ExtResource("shell")',
                     f'script = ExtResource("shell")\ncache_path = "{work.as_posix()}"'))
    (shell / "probe.gd").write_text("""extends Node

# --- State ---

var data_progress: float = 0.0
var saw_partial: bool = false
var saw_warning: bool = false

# --- Lifecycle ---

func _process(_delta: float) -> void:
	var level: Node = get_tree().get_first_node_in_group("level")
	if level != null:
		assert(saw_partial and data_progress == 1.0, "Display resource progress through completion.")
		var registry: Node = level.DR
		var data: Resource = registry.data
		var lesson: Resource = data.campaign.zones[0].levels[0]
		assert(ResourceLoader.has_cached("res://levels/battle/battle_level.tscn"))
		assert(registry.level_by_id(lesson.id) == lesson)
		assert(lesson.battle_music is AudioStream, "Load battle music from the mounted pack.")
		assert(not data.items.is_empty() and not data.skills.is_empty() and not data.enemies.is_empty())
		set_process(false)
		level.quit_game()
		return
	var current: Node = get_tree().current_scene
	if current is GameAppShell:
		var row: StartupProgressView = current.progress_view
		assert(not row.retry_button.visible, "A recoverable update error must not require input.")
		assert(current.find_children("*", "ProgressBar").size() == 1, "Show only the active startup step.")
		assert(not row.progress_bar.indeterminate, "Keep the fill anchored to the start of the bar.")
		if row.status.text == "Загружаем игру…":
			var ratio: float = row.progress_bar.ratio
			assert(ratio >= data_progress, "Resource progress must not move backwards.")
			data_progress = ratio
			saw_partial = saw_partial or (ratio > 0.0 and ratio < 1.0)
			var alert: UIAlert = current.startup_alert
			if alert.is_visible_in_tree() and ratio > 0.0 and not saw_warning:
				assert(alert.kind == UIAlert.Kind.WARNING and not alert.message.is_empty())
				assert(alert.get_global_rect().end.y < row.get_global_rect().position.y)
				print("WARNING ABOVE PROGRESS: ", alert.title, " ", alert.message)
				saw_warning = true
""")

    def run(name: str, *args: str) -> str:
        log = work / f"{name}.log"
        result = subprocess.run(["godot", "--headless", "--path", shell, "--log-file", log,
                                 *args, "--", "--test-profile"], stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, timeout=45)
        if result.returncode or any(marker in result.stdout for marker in ("ERROR:", "WARNING:")):
            raise RuntimeError(result.stdout)
        assert "private-test-value" not in result.stdout + log.read_text(), "Do not log signed redirect URLs."
        return result.stdout

    run("import", "--import")
    first = run("first")
    assert f"GET {url.removeprefix('http://')} redirect=0: HTTP 302" in first, first
    assert "redirect=1: HTTP 200, RESULT_SUCCESS (0)" in first and "Индекс: r1" in first, first
    assert "Извлекаем игру" in first and "Проверяем пакеты" in first and "Игра готова" in first, first
    marker = work / game_content.CHANNEL / "last-check"
    def skip_check(name: str) -> str:
        before = Releases.requests
        output = run(name)
        assert Releases.requests == before and "Проверяем обновления" not in output, output
        assert "До следующей проверки обновлений" in output and "Игра готова" in output, output
        assert "WARNING ABOVE PROGRESS" not in output, output
        return output

    repeat = skip_check("repeat")
    assert "Игра готова" in repeat and "Извлекаем" not in repeat and "Проверяем пакеты" not in repeat, repeat
    assert "WARNING ABOVE PROGRESS" not in first + repeat
    Releases.manifest.update(revision=2, patch=dict(size=6, sha256="b" * 64, baseSha256=base["sha256"]))
    past = time.time() - 3600
    os.utime(marker, (past, past))
    failed = run("failed")
    assert "Пакет: patch-" in failed, failed
    assert "WARNING ABOVE PROGRESS" in failed and "Игра готова" in failed, failed
    assert not (work / game_content.CHANNEL / "current.json").exists()
    Releases.offline = True
    future = time.time() + 3600
    os.utime(marker, (future, future))
    offline = run("offline")
    assert "redirect=1: HTTP 503" in offline, offline
    assert "WARNING ABOVE PROGRESS" in offline and "Игра готова" in offline, offline
    skip_check("repeat-after-error")


if __name__ == "__main__":
    output = ROOT / "temp/ui-review"
    output.mkdir(parents=True, exist_ok=True)
    (output.parent / ".gdignore").touch()
    with tempfile.TemporaryDirectory(dir=output) as directory, ThreadingHTTPServer(("127.0.0.1", 0), Releases) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            check(Path(directory), Path(sys.argv[1]), f"http://127.0.0.1:{server.server_port}")
        finally:
            server.shutdown()
    print("PASS: initial install, hourly checks, clock rollback and recovery after a corrupt patch or server error")
