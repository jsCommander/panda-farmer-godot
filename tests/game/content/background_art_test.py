"""Representative pixel fixtures for the two background composition rules; no game launches."""

import unittest

from PIL import Image, ImageDraw

from .background_art import HORIZON_TOLERANCE, HORIZON_Y, measure


def landscape(horizon: int = 270) -> Image.Image:
    image: Image.Image = Image.new("RGB", (960, 540))
    draw: ImageDraw.ImageDraw = ImageDraw.Draw(image)
    for y in range(540):
        color: tuple[int, int, int] = (100 + y // 12, 180, 230) if y < horizon else (90, 150 + y // 30, 65)
        draw.line((0, y, 959, y), fill=color)
    draw.line((0, horizon, 959, horizon), fill="#223322", width=3)
    # Detailed artwork is legitimate at either side, outside the learning corridor.
    for x in (20, 820):
        draw.rectangle((x, 20, x + 100, horizon - 5), fill="#573b28", outline="black", width=5)
        draw.ellipse((x - 10, 10, x + 110, 110), fill="#247d30", outline="black", width=5)
    return image


class BackgroundArtTest(unittest.TestCase):
    def test_allows_a_couple_of_small_ground_accents_away_from_the_learning_block(self) -> None:
        image: Image.Image = landscape()
        draw: ImageDraw.ImageDraw = ImageDraw.Draw(image)
        draw.ellipse((25, 350, 60, 370), fill="#777766", outline="black", width=3)
        draw.polygon(((900, 470), (920, 450), (935, 480)), fill="#4c9632", outline="black", width=3)
        self.assertEqual(measure(image).issues, [])

    def test_keeps_smooth_sky_and_side_details_but_rejects_an_object_behind_the_learning_block(self) -> None:
        image: Image.Image = landscape()
        self.assertEqual(measure(image).issues, [])
        ImageDraw.Draw(image).rectangle((460, 45, 490, 85), fill="#aa4422", outline="black", width=4)
        result = measure(image)
        self.assertGreater(result.detail_pixels, 0)
        self.assertTrue(any("learning area" in issue for issue in result.issues))

    def test_uses_the_same_composition_at_different_source_sizes_and_for_an_interior(self) -> None:
        image: Image.Image = landscape()
        self.assertEqual(measure(image.resize((1536, 864))).issues, [])
        interior: Image.Image = Image.new("RGB", (1536, 864), "#38626a")
        draw: ImageDraw.ImageDraw = ImageDraw.Draw(interior)
        draw.rectangle((0, 432, 1535, 863), fill="#565274")
        draw.line((0, 432, 1535, 432), fill="#1e2030", width=4)
        self.assertEqual(measure(interior).issues, [])

    def test_requires_a_real_horizon_at_the_shared_height(self) -> None:
        result = measure(landscape())
        self.assertIsNotNone(result.horizon_y)
        self.assertAlmostEqual(result.horizon_y, HORIZON_Y, delta=HORIZON_TOLERANCE)
        self.assertTrue(any("ground boundary" in issue for issue in measure(landscape(200)).issues))
        self.assertTrue(any("ground boundary" in issue for issue in measure(landscape(340)).issues))
        missing = measure(Image.new("RGB", (960, 540), "#72bde8"))
        self.assertIsNone(missing.horizon_y)
        self.assertTrue(any("cannot trace" in issue for issue in missing.issues))

    def test_rejects_a_sloping_horizon_even_when_its_median_is_at_the_correct_height(self) -> None:
        image: Image.Image = Image.new("RGB", (960, 540), "#72bde8")
        draw: ImageDraw.ImageDraw = ImageDraw.Draw(image)
        draw.polygon(((0, 210), (959, 330), (959, 539), (0, 539)), fill="#68a544")
        draw.line((0, 210, 959, 330), fill="#223322", width=3)
        result = measure(image)
        self.assertAlmostEqual(result.horizon_y, HORIZON_Y, delta=HORIZON_TOLERANCE)
        self.assertTrue(any("ground boundary" in issue for issue in result.issues))
