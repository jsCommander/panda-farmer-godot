"""Keep the shipped SFX byte-identical to the user's audition choices."""

import hashlib
import json
import unittest
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REVIEW = ROOT / "audio_review"
EXPECTED = dict(zip(
    ("hit", "whoosh", "magic", "landing", "footstep", "reward", "correct", "incorrect",
     "complete", "ui_hover", "ui_click", "ui_confirm", "ui_open", "ui_back"),
    ("A", "A", "C", "A", "A", "A", "A", "B", "B", "C", "B", "B", "B", "C"),
))


class AudioAssetsTest(unittest.TestCase):
    def test_approved_selection_and_runtime_files(self) -> None:
        selection = json.loads((REVIEW / "sfx-selection.json").read_text())
        catalog = json.loads((REVIEW / "data.js").read_text().split("window.SFX_CATALOG = ", 1)[1].rstrip(";\n"))
        self.assertEqual({item["event"]: item["letter"] for item in selection["selections"]}, EXPECTED)
        self.assertEqual(len(selection["selections"]), 14)
        for item in selection["selections"]:
            with self.subTest(event=item["event"]):
                category = next(entry for entry in catalog["categories"] if entry["id"] == item["event"])
                variant = next(entry for entry in category["variants"] if entry["letter"] == item["letter"])
                for key in ("title", "source", "original", "preview"):
                    self.assertEqual(item[key], variant[key])
                runtime = ROOT / "assets/audio/sfx" / (item["event"] + ".wav")
                self.assertEqual(runtime.read_bytes(), (REVIEW / item["preview"]).read_bytes())
                self.assertEqual(hashlib.sha256(runtime.read_bytes()).hexdigest(), variant["preview_sha256"])
                settings = runtime.with_suffix(".wav.import").read_text()
                for setting in ("edit/trim=false", "edit/normalize=false", "edit/loop_mode=0", "compress/mode=0"):
                    self.assertIn(setting, settings)
                with wave.open(str(runtime)) as audio:
                    self.assertEqual((audio.getframerate(), audio.getsampwidth()), (44100, 2))
                    self.assertGreater(audio.getnframes(), 0)
        self.assertEqual({path.stem for path in (ROOT / "assets/audio/sfx").glob("*.wav")}, set(EXPECTED))

    def test_license_and_review_export_boundary(self) -> None:
        self.assertEqual((ROOT / "assets/audio/sfx/CC0-1.0.txt").read_bytes(), (REVIEW / "licenses/CC0-1.0.txt").read_bytes())
        self.assertTrue((REVIEW / ".gdignore").is_file())
        for path in ("game_data/audio/default_audio.tres", "game_data/battle/default_feedback.tres"):
            self.assertNotIn("res://audio_review/", (ROOT / path).read_text())


if __name__ == "__main__":
    unittest.main()
