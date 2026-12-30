"""Measure authored equipment PNGs in panda-local coordinates, without Godot."""

from __future__ import annotations

import cmath
import json
import math
import re
import unittest
from collections.abc import Iterator
from dataclasses import dataclass
from functools import cache
from pathlib import Path
from uuid import uuid4

from PIL import Image, ImageDraw

from .authored_data import Content, catalog, enum
from .resource_checks_test import ROOT


def nodes(path: Path) -> tuple[dict[str, Path], dict[str, dict[str, str]]]:
    text = path.read_text(encoding="utf-8")
    external = {identity: ROOT / target.removeprefix("res://") for target, identity in
                re.findall(r'\[ext_resource [^\n]*path="([^"]+)"[^\n]*id="([^"]+)"\]', text)}
    parts = re.split(r'(?m)^\[node name="([^"]+)"[^\n]*\]\s*$', text)
    return external, {name: dict(re.findall(r'(?m)^(\w+) = ([^\n]+)', body))
                      for name, body in zip(parts[1::2], parts[2::2])}


def vector(value: str) -> complex:
    x, y = value.removeprefix("Vector2(").removesuffix(")").split(",")
    return complex(float(x), float(y))


@cache
def texture(path: Path) -> Image.Image:
    with Image.open(path) as image:
        return image.convert("RGBA")


@dataclass
class Sprite:
    image: Image.Image
    position: complex = 0j
    offset: complex = 0j
    scale: complex = 1 + 1j
    rotation: float = 0.0

    def point(self, pixel: complex) -> complex:
        local = pixel + self.offset - complex(self.image.width, self.image.height) / 2
        return self.position + complex(local.real * self.scale.real, local.imag * self.scale.imag) * cmath.exp(1j * self.rotation)

    def pixel(self, point: complex) -> complex:
        local = (point - self.position) * cmath.exp(-1j * self.rotation)
        return complex(local.real / self.scale.real, local.imag / self.scale.imag) - self.offset + complex(self.image.width, self.image.height) / 2

    def contains(self, point: complex) -> bool:
        pixel = self.pixel(point)
        return (0 <= pixel.real < self.image.width and 0 <= pixel.imag < self.image.height
                and self.image.getpixel((math.floor(pixel.real), math.floor(pixel.imag)))[3] >= 128)

    def points(self) -> Iterator[complex]:
        alpha = self.image.getchannel("A")
        for y in range(alpha.height):
            for x in range(alpha.width):
                if alpha.getpixel((x, y)) >= 128:
                    yield self.point(complex(x + 0.5, y + 0.5))


class EquipmentFit:
    def __init__(self) -> None:
        self.external, self.rig = nodes(ROOT / "components/rigs/panda/panda_rig.tscn")
        _, zones = nodes(ROOT / "tests/game/content/fixtures/equipment_fit.tscn")
        self.zones: dict[str, list[complex]] = {}
        for name, fields in zones.items():
            if "polygon" in fields:
                values = [float(value) for value in fields["polygon"].removeprefix("PackedVector2Array(").removesuffix(")").split(",")]
                self.zones[name] = [complex(x, y) for x, y in zip(values[::2], values[1::2])]
        # Head-local neutral pose. The face is drawn in body texture coordinates.
        self.zoom = vector(self.rig["Motion"]["scale"]).real
        origin = vector(self.rig["Face"]["position"])
        body = self.sprite("Body")
        self.face = [body.point(complex(x, y) + origin + complex(*body.image.size) / 2)
                     for cx, cy, rx, ry in ((229, 204, 60, 61), (354, 182, 36, 47), (307, 326, 64, 31))
                     for y in range(cy - ry, cy + ry) for x in range(cx - rx, cx + rx)
                     if ((x-cx)/rx)**2 + ((y-cy)/ry)**2 <= 1]
        self.contacts = {True: self.samples("HeadSeatArea"), False: self.samples("HandGripArea")}
        if not all(self.contacts.values()):
            raise ValueError("Equipment contact zones must overlap the forehead and paw")
        self.ground = -sum(vector(self.rig[name]["position"]).imag for name in ("Hip", "Chest", "Head")) * self.zoom

    def sprite(self, name: str) -> Sprite:
        fields = self.rig[name]
        identity = re.fullmatch(r'ExtResource\("([^"]+)"\)', fields["texture"])[1]
        return Sprite(texture(self.external[identity]), vector(fields.get("position", "Vector2(0, 0)")),
                      vector(fields.get("offset", "Vector2(0, 0)")), vector(fields["scale"]) * self.zoom)

    @staticmethod
    def inside(point: complex, polygon: list[complex]) -> bool:
        result = False
        for left, right in zip(polygon, polygon[1:] + polygon[:1]):
            if (left.imag > point.imag) != (right.imag > point.imag):
                if point.real < (right.real - left.real) * (point.imag - left.imag) / (right.imag - left.imag) + left.real:
                    result = not result
        return result

    def samples(self, zone: str) -> list[complex]:
        polygon = self.zones[zone]
        return [complex(x + 0.5, y + 0.5)
                for y in range(math.floor(min(p.imag for p in polygon)), math.ceil(max(p.imag for p in polygon)))
                for x in range(math.floor(min(p.real for p in polygon)), math.ceil(max(p.real for p in polygon)))
                if self.inside(complex(x + 0.5, y + 0.5), polygon)]

    def item_sprite(self, item: Content) -> Sprite:
        head = item.value("slot") == enum("EquipmentSlotKind")["HEAD"]
        anchor = self.rig["HeadSeat" if head else "HandAnchor"]
        grip = sum(self.contacts[False]) / len(self.contacts[False])
        angle = 0 if head else math.radians(83.1)
        rotation = angle + float(anchor.get("rotation", "0"))
        position = vector(anchor["position"]) * self.zoom * cmath.exp(1j * angle)
        if not head:
            position += grip
        scale = vector(item.fields.get("item_scale", "Vector2(1, 1)")) * self.zoom
        path = ROOT / item.asset("texture").removeprefix("res://")
        if "hanging_grip" in item.fields:
            offset = complex(*texture(path).size) / 2 - vector(item.fields["hanging_grip"])
            return Sprite(texture(path), grip, offset, scale * 0.30)
        if not head:
            worn = texture(ROOT / item.asset("worn_texture").removeprefix("res://"))
            return Sprite(worn, position, (166 - worn.height / 2) * 1j,
                          scale * vector(anchor["scale"]).real, rotation)
        return Sprite(texture(path), position, vector(item.fields.get("offset", "Vector2(0, 0)")),
                      scale * vector(anchor["scale"]).real, rotation + math.radians(item.value("rotation_degrees")))

    def measure(self, sprite: Sprite, head: bool) -> dict:
        polygon = self.zones["HeadAllowedArea" if head else "HandAllowedArea"]
        outside, grounded = [], []
        for point in sprite.points():
            if not self.inside(point, polygon):
                outside.append(point)
            if point.imag > self.ground:
                grounded.append(point)
        covered = [point for point in self.face if sprite.contains(point)]
        coverage = sum(sprite.contains(point) for point in self.contacts[head]) / len(self.contacts[head])
        issues = []
        for points, message in ((outside, "outside the allowed zone"), (grounded, "below the soles"), (covered, "face pixels covered")):
            if points:
                issues.append(f"{len(points)} pixels {message}")
        if coverage < (0.9 if head else 0.2):
            issues.append(f"{'forehead' if head else 'paw'} coverage {coverage:.1%}")
        return {"issues": issues, "coverage": coverage, "marked": outside + grounded + covered}

    def report(self, sprite: Sprite, result: dict, path: Path) -> None:
        canvas = Image.new("RGBA", (600, 800), "#f2f2ed")
        origin = 300 + 410j
        for part in [self.sprite("Body"), sprite]:
            zero = part.pixel(-origin)
            x, y = part.pixel(1 - origin) - zero, part.pixel(1j - origin) - zero
            layer = part.image.transform(canvas.size, Image.Transform.AFFINE,
                                         (x.real, y.real, zero.real, x.imag, y.imag, zero.imag))
            canvas.alpha_composite(layer)
        draw = ImageDraw.Draw(canvas)
        for polygon in self.zones.values():
            draw.line([(point.real + origin.real, point.imag + origin.imag) for point in polygon + polygon[:1]], fill="#288749", width=1)
        for point in result["marked"]:
            draw.point((math.floor(point.real + origin.real), math.floor(point.imag + origin.imag)), fill="red")
        canvas.save(path)


class EquipmentFitTest(unittest.TestCase):
    def check_armor(self, fixture: EquipmentFit, item: Content, body: bool) -> None:
        image = texture(ROOT / item.asset("texture").removeprefix("res://"))
        left, top, right, bottom = image.getchannel("A").point(lambda a: 255 if a >= 128 else 0).getbbox()
        for name in (["Cuirass"] if body else ["NearBoot", "FarBoot"]):
            anchor = vector(fixture.rig[name]["position"])
            sprite = Sprite(image, anchor, vector(item.fields.get("offset", "Vector2(0, 0)")),
                            vector(item.fields["item_scale"]), math.radians(item.value("rotation_degrees")))
            start = sprite.point(complex(left, top))
            end = sprite.point(complex(right, bottom))
            if body:
                self.assertTrue(sprite.contains(65j) and sprite.contains(55 + 60j) and sprite.contains(-55 + 60j))
                self.assertFalse(any(sprite.contains(point / fixture.zoom) for point in fixture.face))
                self.assertTrue(-100 <= start.real < end.real <= 100 and end.imag * fixture.zoom < fixture.ground)
            else:
                self.assertTrue(sprite.contains(0j) and sprite.contains(20 + 10j))
                self.assertTrue(-30 <= start.real < end.real <= 40 and -30 <= start.imag < end.imag <= 28)

    def test_authored_equipment_fits_shared_panda_zones(self) -> None:
        fixture = EquipmentFit()
        output = ROOT / "temp/ui-review/equipment-fit" / uuid4().hex[:12]
        manifest: list[dict] = []
        for item in catalog("item", "item_data.gd"):
            with self.subTest(item=str(item.resource.path.relative_to(ROOT))):
                slots = enum("EquipmentSlotKind")
                if item.value("slot") in (slots["BODY"], slots["FEET"]):
                    self.check_armor(fixture, item, item.value("slot") == slots["BODY"])
                    continue
                sprite = fixture.item_sprite(item)
                if "worn_texture" in item.fields:
                    self.assertEqual(sprite.image.size, (512, 760))
                    # Check the center and both exposed sections of the grip.
                    for y in (sprite.image.height - delta for delta in (255, 166, 77)):
                        opaque = [x for x in range(512) if sprite.image.getpixel((x, y))[3] >= 128]
                        self.assertTrue(set(range(237, 276)).issubset(opaque), item.identity)
                        self.assertLessEqual(len(opaque), 48, item.identity)
                result = fixture.measure(sprite, item.value("slot") == enum("EquipmentSlotKind")["HEAD"])
                if result["issues"]:
                    output.mkdir(parents=True, exist_ok=True)
                    (ROOT / "temp/.gdignore").touch()
                    fixture.report(sprite, result, output / (item.identity + ".png"))
                    manifest.append({"resource": str(item.resource.path.relative_to(ROOT)), "id": item.identity,
                                     "coverage": result["coverage"], "issues": result["issues"]})
                    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
                self.assertEqual(result["issues"], [], item.identity + ": " + "; ".join(result["issues"]) + f"; overlays: {output.relative_to(ROOT)}")

    def test_detects_detached_oversized_face_covering_and_grounded_art(self) -> None:
        fixture = EquipmentFit()
        # A tiny synthetic opaque image isolates geometry from the item catalog.
        sprite = Sprite(Image.new("RGBA", (140, 7), "white"), -60 - 144j, 70 + 3.5j)
        self.assertEqual(fixture.measure(sprite, True)["issues"], [])
        sprite.position -= 60j
        self.assertIn("forehead coverage", "; ".join(fixture.measure(sprite, True)["issues"]))
        sprite.position = 16 - 53j
        sprite.image = Image.new("RGBA", (150, 100), "white")
        self.assertIn("face pixels covered", "; ".join(fixture.measure(sprite, True)["issues"]))
        sprite.image = Image.new("RGBA", (600, 600), "white")
        self.assertIn("outside the allowed zone", "; ".join(fixture.measure(sprite, True)["issues"]))
        sprite.position = complex(0, fixture.ground + 500)
        self.assertIn("below the soles", "; ".join(fixture.measure(sprite, False)["issues"]))


if __name__ == "__main__":
    unittest.main()
