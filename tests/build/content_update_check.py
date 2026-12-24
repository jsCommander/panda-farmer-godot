"""Run explicitly with the path to a Game Content export after Godot import."""

import json
import shutil
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from scripts import game_content


class Releases(BaseHTTPRequestHandler):
    manifest: dict

    def do_GET(self) -> None:
        body = json.dumps(self.manifest).encode() if "latest.json" in self.path else b"broken"
        self.send_response(200)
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

# --- Lifecycle ---

func _process(_delta: float) -> void:
	var level: Node = get_tree().get_first_node_in_group("level")
	if level != null:
		set_process(false)
		level.quit_game()
		return
	var current: Node = get_tree().current_scene
	if current is GameAppShell:
		var row: StartupProgressView = current.progress_view
		assert(current.find_children("*", "ProgressBar").size() == 1, "Show only the active startup step.")
		if row.retry_button.visible:
			print("ACTION: ", row.retry_button.text)
			row.retry_button.pressed.emit()
""")

    def run(name: str, *args: str) -> str:
        log = work / f"{name}.log"
        result = subprocess.run(["godot", "--headless", "--path", shell, "--log-file", log,
                                 *args, "--", "--test-profile"], stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, timeout=45)
        if result.returncode or any(marker in result.stdout for marker in ("ERROR:", "WARNING:")):
            raise RuntimeError(result.stdout)
        return result.stdout

    run("import", "--import")
    first = run("first")
    assert "Извлекаем игру" in first and "Проверяем пакеты" in first and "Игра готова" in first, first
    repeat = run("repeat")
    assert "Игра готова" in repeat and "Извлекаем" not in repeat and "Проверяем пакеты" not in repeat, repeat
    Releases.manifest.update(revision=2, patch=dict(size=6, sha256="b" * 64, baseSha256=base["sha256"]))
    failed = run("failed")
    assert "ACTION: Играть во встроенную версию" in failed and "Игра готова" in failed, failed
    assert not (work / game_content.CHANNEL / "current.json").exists()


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
    print("PASS: initial install, repeat startup and recovery after a corrupt patch")
