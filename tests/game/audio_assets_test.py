"""Validate the approved runtime SFX, import settings and license."""

import configparser
import fnmatch
import hashlib
import re
import unittest
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "assets/audio/sfx"
EXPECTED = {
    "hit": "8754fa82006271c632c5b77e3c97d28ab6cfc08af38fba36be105145275a7b97",
    "whoosh": "5e823ccd2a58c319a7649436f1f77747578921d7574b9c2f48d5fe05d749f2a5",
    "magic": "f91b1e2e2e505ef213ae0e0cb3e4eb63373ac27bf728fa76191c207e774e555a",
    "landing": "58b9905dbb4f0e371e3c0e44aac70a4dbe245cfe5bb5eecd8302bcac707b065e",
    "footstep": "f71f13882eed768bb2445f583e6da076fd6286f9fbf44f08ab59dd791f48de6e",
    "reward": "da1a8b6bdcfbbe5e2ace5016fa25a1f5164d15c7f89818432a0654d91fdf308b",
    "correct": "2abc808ace8954ff9a40667d964451ab6955e42341ca22d94a211a9697d313c5",
    "incorrect": "4f0ef597bd419e070d0d1d231cc7813623191d232d5c6d0ed11bfdd4802be3e2",
    "complete": "17c49785adce541ad98f3d1582bbe106224407afd8aeaf699ad290cec2fc4484",
    "ui_hover": "af05e94867e8f8abc2f8a885f9fc6a7f3550a001337e2f0f4bb2a71494b0c842",
    "ui_click": "81af77a4e43745ca6be7ac1e80b8f4916265bc9632f2729188064d8392f11da4",
    "ui_confirm": "0f2e0db5b97bca21e82fdbebd5e34a9c7632a7dc9373fa9fd22acd0336b4ab8f",
    "ui_open": "8d2088b7652614390d94294f9466262d65d5a1a0bf2a028a914909cdc07bc631",
    "ui_back": "b3904763a64f61ac671c2a670b6aaa1b9c0c48a6375c0a2d22388f9a3b52850f",
}


class AudioAssetsTest(unittest.TestCase):
    def test_approved_runtime_files(self) -> None:
        self.assertEqual(len(EXPECTED), 14)
        for event, digest in EXPECTED.items():
            with self.subTest(event=event):
                runtime = SFX / (event + ".wav")
                self.assertEqual(hashlib.sha256(runtime.read_bytes()).hexdigest(), digest)
                settings = runtime.with_suffix(".wav.import").read_text()
                for setting in ("edit/trim=false", "edit/normalize=false", "edit/loop_mode=0", "compress/mode=0"):
                    self.assertIn(setting, settings)
                with wave.open(str(runtime)) as audio:
                    self.assertEqual((audio.getframerate(), audio.getsampwidth()), (44100, 2))
                    self.assertGreater(audio.getnframes(), 0)
        self.assertEqual({path.stem for path in SFX.glob("*.wav")}, set(EXPECTED))

    def test_license_and_runtime_resource_paths(self) -> None:
        self.assertEqual(hashlib.sha256((SFX / "CC0-1.0.txt").read_bytes()).hexdigest(),
                         "a2010f343487d3f7618affe54f789f5487602331c0a8d03f49e9a7c547cf0499")
        presets = configparser.ConfigParser(interpolation=None)
        presets.read(ROOT / "export_presets.cfg")
        android = next(section for section in presets.sections() if presets[section].get("name") == '"Android"')
        excluded = presets[android]["exclude_filter"].strip('"').split(",")
        for path in ("game_data/audio/default_audio.tres", "game_data/battle/default_feedback.tres"):
            resources = re.findall(r'type="AudioStream"[^\n]*path="res://([^"]+)"', (ROOT / path).read_text())
            self.assertTrue(resources, path)
            for resource in resources:
                self.assertEqual(Path(resource).parts[0], "assets")
                self.assertTrue((ROOT / resource).is_file(), resource)
                self.assertFalse(any(fnmatch.fnmatchcase(resource, pattern.strip()) for pattern in excluded),
                                 f"Android must retain the approved runtime audio: {resource}")


if __name__ == "__main__":
    unittest.main()
