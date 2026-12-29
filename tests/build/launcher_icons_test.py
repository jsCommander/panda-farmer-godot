"""Startup artwork must load without cropping the title or launcher panda."""

import configparser
import json
from pathlib import Path
import unittest

from PIL import Image


ROOT = Path(__file__).resolve().parents[2]


class LauncherIconsTest(unittest.TestCase):
    def setUp(self) -> None:
        self.project = configparser.ConfigParser(interpolation=None)
        self.project.read_string("[format]\n" + (ROOT / "project.godot").read_text())
        presets = configparser.ConfigParser(interpolation=None)
        presets.read(ROOT / "export_presets.cfg")
        android = next(section for section in presets.sections()
                       if presets[section].get("name") == '"Android"')
        self.android = presets[android + ".options"]

    def image(self, value: str) -> Image.Image:
        resource = json.loads(value)
        self.assertTrue(resource.startswith("res://"), "Provide explicit artwork instead of a Godot fallback")
        with Image.open(ROOT / resource.removeprefix("res://")) as image:
            self.assertEqual(image.format, "PNG")
            return image.convert("RGBA")

    def test_main_icon_is_explicit_opaque_and_keeps_the_panda_inside_a_circle(self) -> None:
        main = self.image(self.android["launcher_icons/main_192x192"])
        self.assertGreaterEqual(main.width, 192)
        self.assertEqual(main.width, main.height)
        self.assertEqual(main.getchannel("A").getextrema(), (255, 255))
        self.assertEqual(self.project["application"]["config/icon"], self.android["launcher_icons/main_192x192"])
        background = main.getpixel((0, 0))
        self.assertNotEqual(main.getpixel((main.width // 2, main.height // 2)), background)
        radius = main.width * 0.48
        for y in range(main.height):
            for x in range(main.width):
                if (x + 0.5 - main.width / 2) ** 2 + (y + 0.5 - main.height / 2) ** 2 > radius ** 2:
                    self.assertEqual(main.getpixel((x, y)), background,
                                     "Panda features must not be cropped by a round legacy mask")

    def test_adaptive_foreground_survives_the_android_66dp_safe_circle(self) -> None:
        foreground = self.image(self.android["launcher_icons/adaptive_foreground_432x432"])
        self.assertGreaterEqual(foreground.width, 432)
        self.assertEqual(foreground.width, foreground.height)
        alpha = foreground.getchannel("A")
        self.assertIsNotNone(alpha.getbbox(), "Foreground must contain the panda")
        self.assertEqual(alpha.getextrema(), (0, 255))
        radius = foreground.width * 66 / 108 / 2
        for y in range(foreground.height):
            for x in range(foreground.width):
                if (x + 0.5 - foreground.width / 2) ** 2 + (y + 0.5 - foreground.height / 2) ** 2 > radius ** 2:
                    self.assertEqual(alpha.getpixel((x, y)), 0,
                                     "The full panda, not only its face, must stay inside the adaptive safe circle")

    def test_fdroid_catalog_uses_the_same_padded_square_as_the_main_icon(self) -> None:
        resource = json.loads(self.android["launcher_icons/main_192x192"])
        main = ROOT / resource.removeprefix("res://")
        self.assertEqual((ROOT / "fdroid/icon.png").read_bytes(), main.read_bytes(),
                         "F-Droid must publish the padded square, not the unpadded original panda")

    def test_adaptive_background_is_separate_opaque_and_covers_the_canvas(self) -> None:
        background = self.image(self.android["launcher_icons/adaptive_background_432x432"])
        foreground = self.image(self.android["launcher_icons/adaptive_foreground_432x432"])
        self.assertEqual(background.size, foreground.size)
        self.assertEqual(background.getchannel("A").getextrema(), (255, 255))
        self.assertEqual(background.getcolors(maxcolors=2), [(background.width * background.height,
                                                            background.getpixel((0, 0)))])

    def test_boot_illustration_is_packaged_and_fitted_without_cropping(self) -> None:
        application = self.project["application"]
        resource = json.loads(application["boot_splash/image"])
        self.assertTrue(resource.startswith("res://assets/images/application/"),
                        "The selected illustration must be a packaged asset, not a disposable generation preview")
        illustration = self.image(application["boot_splash/image"])
        self.assertGreater(illustration.width, illustration.height)
        self.assertEqual(illustration.getchannel("A").getextrema(), (255, 255))
        # The editor omits unchanged Godot defaults when saving project.godot.
        self.assertTrue(application.getboolean("boot_splash/show_image", fallback=True))
        self.assertEqual(application.getint("boot_splash/stretch_mode", fallback=1), 1,
                         "Keep the whole title and combatants visible using aspect-fit, not cover or distortion")


if __name__ == "__main__":
    unittest.main()
