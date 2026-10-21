#!/usr/bin/env python3
"""Fixture-only tests: python3 -I -m unittest scripts/test_wallpaper_organize.py -v

Fixtures live in a TemporaryDirectory under ~/.cache because gio refuses to trash files on tmpfs (/tmp).
XDG_DATA_HOME points into the same temporary directory, so trashed files never reach the real trash.
The real wallpaper library is never touched.
"""

import hashlib
import importlib.util
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock


SCRIPT = Path(__file__).with_name("wallpaper-organize.py")
FIXTURE_BASE = os.path.expanduser("~/.cache")

spec = importlib.util.spec_from_file_location("wallpaper_organize", SCRIPT)
organize = importlib.util.module_from_spec(spec)
spec.loader.exec_module(organize)


def magick(*args):
    subprocess.run(["magick", *args], check=True, capture_output=True)


def md5_of(path):
    with open(path, "rb") as handle:
        return hashlib.md5(handle.read()).hexdigest()


def write_exif_orientation(source, target, orientation):
    """Copy a JPEG with a minimal little-endian EXIF APP1 segment holding one Orientation tag.

    magick in this environment does not write the tag itself, so the segment is spliced in by hand.
    """
    magick("-size", "1600x900", "xc:#20a060", source)
    tiff = (b"II*\x00" + struct.pack("<I", 8) + struct.pack("<H", 1)
            + struct.pack("<HHI", 0x0112, 3, 1) + struct.pack("<HH", orientation, 0) + struct.pack("<I", 0))
    payload = b"Exif\x00\x00" + tiff
    segment = b"\xff\xe1" + struct.pack(">H", len(payload) + 2) + payload
    with open(source, "rb") as handle:
        data = handle.read()
    with open(target, "wb") as handle:
        handle.write(data[:2] + segment + data[2:])


def tree_snapshot(root):
    entries = []
    for folder, _dirs, files in os.walk(root):
        for name in files:
            path = os.path.join(folder, name)
            entries.append((os.path.relpath(path, root), md5_of(path)))
    return sorted(entries)


class FixtureTestCase(unittest.TestCase):
    """Builds the fixture tree once per test and sets XDG_DATA_HOME to a temp trash."""

    @classmethod
    def setUpClass(cls):
        os.makedirs(FIXTURE_BASE, exist_ok=True)

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="wpo-test-", dir=FIXTURE_BASE)
        self.base = self.temp.name
        self.root = os.path.join(self.base, "wallpapers")
        self.state = os.path.join(self.base, "state")
        self.cache = os.path.join(self.base, "cache", "index.json")
        self.outside = os.path.join(self.base, "outside")
        self.env = dict(os.environ, XDG_DATA_HOME=os.path.join(self.base, "xdg"))
        self.make_fixtures()

    def tearDown(self):
        self.temp.cleanup()

    def path(self, *parts):
        return os.path.join(self.root, *parts)

    def make_fixtures(self):
        os.makedirs(self.path("hyprland_wallpapers", "deep"), exist_ok=True)
        os.makedirs(self.path("copies"), exist_ok=True)
        os.makedirs(self.outside, exist_ok=True)
        magick("-size", "1920x1080", "gradient:#2050a0-#e0a040", self.path("hyprland_wallpapers", "base.jpg"))
        shutil.copyfile(self.path("hyprland_wallpapers", "base.jpg"), self.path("copies", "base_copy.jpg"))
        magick(self.path("hyprland_wallpapers", "base.jpg"), "-modulate", "100,100,140",
               self.path("hyprland_wallpapers", "near.jpg"))
        magick("-size", "640x360", "gradient:#40a060-#a0e0c0", self.path("hyprland_wallpapers", "small.png"))
        magick("-size", "3840x1600", "gradient:#802040-#f0c0a0", self.path("hyprland_wallpapers", "wide.jpg"))
        magick("-size", "800x600", "xc:#100a18", self.path("hyprland_wallpapers", "dark.png"))
        magick("-size", "800x600", "xc:#808080", self.path("hyprland_wallpapers", "grey.png"))
        magick("-size", "1000x700", "xc:#c8b8d8", self.path("hyprland_wallpapers", "pastel.png"))
        magick("-size", "1600x900", "xc:#e00000", self.path("hyprland_wallpapers", "deep", "red.png"))
        magick("-size", "1600x900", "xc:#0040e0", self.path("hyprland_wallpapers", "deep", "blue.png"))
        with open(self.path("hyprland_wallpapers", "fake.jpg"), "w", encoding="utf-8") as handle:
            handle.write("<html><body>not an image</body></html>\n")
        package_image = self.path("Pkg", "contents", "images", "1920x1080.png")
        os.makedirs(os.path.dirname(package_image), exist_ok=True)
        magick("-size", "1920x1080", "gradient:#305030-#c0d0a0", package_image)
        with open(self.path("Pkg", "metadata.json"), "w", encoding="utf-8") as handle:
            handle.write('{"KPlugin": {"Id": "pkg"}}\n')
        shutil.copyfile(package_image, self.path("hyprland_wallpapers", "pkg_copy.png"))
        small_package = self.path("SmallPkg", "contents", "images", "640x360.png")
        os.makedirs(os.path.dirname(small_package), exist_ok=True)
        magick("-size", "640x360", "radial-gradient:#ff8000-#200000", small_package)
        with open(self.path("SmallPkg", "metadata.json"), "w", encoding="utf-8") as handle:
            handle.write('{"KPlugin": {"Id": "smallpkg"}}\n')
        os.makedirs(self.path("Dynamic-Wallpapers", "Dark"), exist_ok=True)
        magick("-size", "1920x1080", "gradient:#101020-#202040", self.path("Dynamic-Wallpapers", "Dark", "dyn.png"))

    def run_cli(self, *args, expect=0):
        command = [sys.executable, "-I", str(SCRIPT), "--root", self.root, "--cache", self.cache,
                   "--state-dir", self.state, *args]
        result = subprocess.run(command, capture_output=True, text=True, env=self.env)
        if expect is not None:
            self.assertEqual(result.returncode, expect, result.stdout + result.stderr)
        return result

    def scan(self):
        return self.run_cli("scan")

    def report(self):
        return json.loads(self.run_cli("report").stdout)

    def write_plan(self, ops):
        plan = os.path.join(self.base, "plan.json")
        with open(plan, "w", encoding="utf-8") as handle:
            json.dump({"ops": ops}, handle)
        return plan

    def images_by_name(self, report):
        return {image["name"]: image for image in report["images"]}


class ScanTests(FixtureTestCase):
    def test_scan_counts_and_incremental_reuse(self):
        result = self.scan()
        lines = result.stdout.splitlines()
        self.assertEqual(lines[-1], "done 15")
        self.assertIn("analysed 15", lines)
        self.assertTrue(any(line.startswith("progress ") for line in lines))
        second = self.scan().stdout.splitlines()
        self.assertIn("analysed 0", second)
        self.assertEqual(second[-1], "done 15")

    def test_changed_file_is_reanalysed_and_gone_file_dropped(self):
        self.scan()
        target = self.path("hyprland_wallpapers", "small.png")
        magick("-size", "700x400", "xc:#ff0000", target)
        gone = self.path("copies", "base_copy.jpg")
        os.rename(gone, os.path.join(self.outside, "moved_away.jpg"))
        lines = self.scan().stdout.splitlines()
        self.assertIn("analysed 1", lines)
        self.assertEqual(lines[-1], "done 14")
        with open(self.cache, encoding="utf-8") as handle:
            entries = json.load(handle)["entries"]
        self.assertNotIn(gone, entries)

    def test_exif_quarter_turn_swaps_reported_size(self):
        rotated = self.path("hyprland_wallpapers", "rotated.jpg")
        write_exif_orientation(os.path.join(self.outside, "plain.jpg"), rotated, orientation=6)
        self.scan()
        image = self.images_by_name(self.report())["rotated.jpg"]
        self.assertEqual((image["w"], image["h"]), (900, 1600))
        self.assertIn("portrait", image["autoTags"])

    def test_missing_root_exits_2(self):
        self.root = os.path.join(self.base, "nope")
        result = self.run_cli("scan", expect=2)
        self.assertIn("root missing", result.stderr)

    def test_report_without_cache_exits_2(self):
        result = self.run_cli("report", expect=2)
        self.assertIn("run scan first", result.stderr)


class ReportTests(FixtureTestCase):
    def setUp(self):
        super().setUp()
        self.scan()
        self.report_data = self.report()
        self.by_name = self.images_by_name(self.report_data)

    def test_top_level_fields(self):
        self.assertEqual(self.report_data["screen"], [1920, 1080])
        self.assertEqual(self.report_data["count"], 15)
        self.assertEqual(self.report_data["root"], self.root)

    def test_image_fields_and_folder(self):
        base = self.by_name["base.jpg"]
        self.assertEqual(base["folder"], "hyprland_wallpapers")
        self.assertEqual(self.by_name["dyn.png"]["folder"], os.path.join("Dynamic-Wallpapers", "Dark"))
        for key in ("path", "name", "w", "h", "size", "md5", "dhash", "lightness", "saturation",
                    "hueHist", "broken", "protected", "autoTags", "proposedFolder"):
            self.assertIn(key, base)
        self.assertEqual(len(base["dhash"]), 16)
        self.assertAlmostEqual(sum(base["hueHist"]), 1.0, places=3)

    def test_exact_duplicate_keeps_shortest_path(self):
        groups = [group for group in self.report_data["exactDupes"]
                  if group["keep"].endswith("base_copy.jpg")]
        self.assertEqual(len(self.report_data["exactDupes"]), 2)
        # Shortest path wins the keeper slot, so copies/ beats hyprland_wallpapers/.
        self.assertEqual(groups[0]["keep"], self.path("copies", "base_copy.jpg"))
        self.assertEqual(groups[0]["others"], [self.path("hyprland_wallpapers", "base.jpg")])

    def test_package_copy_is_other_and_package_file_is_keep(self):
        package_group = [group for group in self.report_data["exactDupes"]
                         if group["keep"].endswith(os.path.join("Pkg", "contents", "images", "1920x1080.png"))]
        self.assertEqual(len(package_group), 1)
        self.assertEqual(package_group[0]["others"], [self.path("hyprland_wallpapers", "pkg_copy.png")])
        package_image = self.by_name["1920x1080.png"]
        self.assertTrue(package_image["protected"])
        self.assertIsNone(package_image["proposedFolder"])

    def test_near_duplicate_pair_within_threshold(self):
        pairs = self.report_data["nearDupes"]
        names = {(os.path.basename(p["a"]), os.path.basename(p["b"])) for p in pairs}
        base_near = ("base.jpg", "near.jpg")
        self.assertTrue(base_near in names or tuple(reversed(base_near)) in names, pairs)
        for pair in pairs:
            self.assertLessEqual(pair["distance"], organize.NEAR_DUPE_MAX)
            self.assertNotEqual(self.by_name[os.path.basename(pair["a"])]["md5"],
                                self.by_name[os.path.basename(pair["b"])]["md5"])

    def test_low_res_and_broken(self):
        self.assertIn(self.path("hyprland_wallpapers", "small.png"), self.report_data["lowRes"])
        self.assertIn(self.path("hyprland_wallpapers", "fake.jpg"), self.report_data["broken"])
        fake = self.by_name["fake.jpg"]
        self.assertTrue(fake["broken"])
        self.assertIsNone(fake["w"])
        self.assertIsNone(fake["md5"])
        self.assertEqual(fake["autoTags"], [])
        self.assertIsNone(fake["proposedFolder"])
        self.assertNotIn(self.path("hyprland_wallpapers", "fake.jpg"), self.report_data["lowRes"])

    def test_protected_small_image_is_not_low_res(self):
        small_package = self.path("SmallPkg", "contents", "images", "640x360.png")
        self.assertTrue(self.by_name["640x360.png"]["protected"])
        self.assertNotIn(small_package, self.report_data["lowRes"])

    def test_no_near_pair_is_protected_on_both_sides(self):
        for pair in self.report_data["nearDupes"]:
            protected = [self.by_name[os.path.basename(pair[side])]["protected"] for side in ("a", "b")]
            self.assertFalse(all(protected), pair)

    def test_tags_and_folders(self):
        wide = self.by_name["wide.jpg"]
        self.assertIn("ultrawide", wide["autoTags"])
        self.assertIn("4k", wide["autoTags"])
        self.assertEqual(wide["proposedFolder"], "Warm")
        dark = self.by_name["dark.png"]
        self.assertIn("dark", dark["autoTags"])
        self.assertEqual(dark["proposedFolder"], "Night")
        self.assertEqual(self.by_name["grey.png"]["proposedFolder"], "Mono")
        self.assertIn("mono", self.by_name["grey.png"]["autoTags"])
        self.assertEqual(self.by_name["pastel.png"]["proposedFolder"], "Pastel")
        self.assertIn("pastel", self.by_name["pastel.png"]["autoTags"])
        self.assertEqual(self.by_name["red.png"]["proposedFolder"], "Warm")
        self.assertIn("red", self.by_name["red.png"]["autoTags"])
        self.assertEqual(self.by_name["blue.png"]["proposedFolder"], "Cool")
        self.assertIn("blue", self.by_name["blue.png"]["autoTags"])
        self.assertIn("16:9", self.by_name["base.jpg"]["autoTags"])
        self.assertIn("fhd", self.by_name["base.jpg"]["autoTags"])

    def test_protected_dynamic_wallpaper_has_no_folder(self):
        dyn = self.by_name["dyn.png"]
        self.assertTrue(dyn["protected"])
        self.assertIsNone(dyn["proposedFolder"])

    def test_histogram_families_for_pure_colours(self):
        red = self.by_name["red.png"]["hueHist"]
        self.assertGreater(red[0], 0.9)
        grey = self.by_name["grey.png"]["hueHist"]
        self.assertTrue(all(value == 0 for value in grey))


class HelperTests(unittest.TestCase):
    def test_hue_family_boundaries(self):
        self.assertEqual(organize.hue_family(0), 0)
        self.assertEqual(organize.hue_family(14.9), 0)
        self.assertEqual(organize.hue_family(15), 1)
        self.assertEqual(organize.hue_family(200), 5)
        self.assertEqual(organize.hue_family(344.9), 7)
        self.assertEqual(organize.hue_family(345), 0)

    def test_dhash_bit_order(self):
        # Column 0 brighter than column 1 in every row: first bit of each row is the MSB of its byte.
        gray = bytearray(72)
        for row in range(8):
            gray[row * 9] = 255
        self.assertEqual(organize.dhash_hex(bytes(gray)), "8080808080808080")
        # Only the last column darker than its left neighbour: the LSB of each row byte is set.
        gray = bytearray([200] * 72)
        for row in range(8):
            gray[row * 9 + 8] = 0
        self.assertEqual(organize.dhash_hex(bytes(gray)), "0101010101010101")

    def test_aspect_tags(self):
        self.assertEqual(organize.aspect_tag(1080, 1920), "portrait")
        self.assertEqual(organize.aspect_tag(1920, 1200), "16:10")
        self.assertEqual(organize.aspect_tag(1920, 1080), "16:9")
        self.assertEqual(organize.aspect_tag(3840, 1600), "ultrawide")
        self.assertIsNone(organize.aspect_tag(1280, 1024))

    def test_resolution_tags(self):
        self.assertEqual(organize.resolution_tag(3840), "4k")
        self.assertEqual(organize.resolution_tag(2560), "qhd")
        self.assertEqual(organize.resolution_tag(1920), "fhd")
        self.assertEqual(organize.resolution_tag(1024), "low")


class ApplyTests(FixtureTestCase):
    def setUp(self):
        super().setUp()
        self.scan()

    def happy_ops(self):
        return [
            {"op": "trash", "from": self.path("copies", "base_copy.jpg")},
            {"op": "move", "from": self.path("hyprland_wallpapers", "small.png"),
             "to": self.path("lowres", "small.png")},
            {"op": "rename", "from": self.path("hyprland_wallpapers", "dark.png"),
             "to": self.path("hyprland_wallpapers", "night-01.png")},
        ]

    def test_happy_path_trash_move_rename_journal_and_cache(self):
        plan = self.write_plan(self.happy_ops())
        result = self.run_cli("apply", plan)
        lines = result.stdout.splitlines()
        self.assertIn(f"trashed {self.path('copies', 'base_copy.jpg')}", lines)
        self.assertIn(f"map {self.path('hyprland_wallpapers', 'small.png')}\t{self.path('lowres', 'small.png')}",
                      lines)
        self.assertIn(f"map {self.path('hyprland_wallpapers', 'dark.png')}\t"
                      f"{self.path('hyprland_wallpapers', 'night-01.png')}", lines)
        self.assertTrue(lines[-1].startswith("journal "))
        self.assertFalse(os.path.exists(self.path("copies", "base_copy.jpg")))
        self.assertTrue(os.path.exists(self.path("lowres", "small.png")))
        self.assertTrue(os.path.exists(self.path("hyprland_wallpapers", "night-01.png")))
        trash_names = os.listdir(os.path.join(self.env["XDG_DATA_HOME"], "Trash", "files"))
        self.assertEqual(trash_names, ["base_copy.jpg"])
        journal_path = lines[-1][len("journal "):]
        with open(journal_path, encoding="utf-8") as handle:
            journal = json.load(handle)
        self.assertEqual(journal["root"], self.root)
        self.assertEqual([op["op"] for op in journal["ops"]], ["trash", "move", "rename"])
        self.assertTrue(journal["ops"][0]["trashInfo"].startswith("base_copy.jpg"))
        with open(self.cache, encoding="utf-8") as handle:
            entries = json.load(handle)["entries"]
        self.assertIn(self.path("lowres", "small.png"), entries)
        self.assertNotIn(self.path("hyprland_wallpapers", "small.png"), entries)
        self.assertIn(self.path("hyprland_wallpapers", "night-01.png"), entries)
        self.assertNotIn(self.path("copies", "base_copy.jpg"), entries)

    def test_folder_rekey_for_moved_directory(self):
        plan = self.write_plan([{"op": "move", "from": self.path("hyprland_wallpapers", "deep"),
                                 "to": self.path("archive", "deep")}])
        self.run_cli("apply", plan)
        with open(self.cache, encoding="utf-8") as handle:
            entries = json.load(handle)["entries"]
        self.assertIn(self.path("archive", "deep", "red.png"), entries)
        self.assertNotIn(self.path("hyprland_wallpapers", "deep", "red.png"), entries)


class ApplyValidationTests(FixtureTestCase):
    def setUp(self):
        super().setUp()
        self.scan()
        self.before = tree_snapshot(self.root)

    def assert_rejected(self, ops, reason, index=0):
        plan = self.write_plan(ops)
        result = self.run_cli("apply", plan, expect=3)
        self.assertIn(f"error {index} {reason}", result.stdout.splitlines())
        self.assertEqual(tree_snapshot(self.root), self.before)
        self.assertFalse(os.path.exists(self.state))
        self.assertFalse(os.path.exists(os.path.join(self.env["XDG_DATA_HOME"], "Trash")))

    def test_missing(self):
        self.assert_rejected([{"op": "trash", "from": self.path("nothing.jpg")}], "missing")

    def test_outside_root_source(self):
        outside_file = os.path.join(self.outside, "stray.jpg")
        shutil.copyfile(self.path("hyprland_wallpapers", "base.jpg"), outside_file)
        self.before = tree_snapshot(self.root)
        self.assert_rejected([{"op": "trash", "from": outside_file}], "outside-root")

    def test_outside_root_target(self):
        self.assert_rejected([{"op": "move", "from": self.path("copies", "base_copy.jpg"),
                               "to": os.path.join(self.outside, "base_copy.jpg")}], "outside-root")

    def test_protected_package_file(self):
        self.assert_rejected([{"op": "trash", "from": self.path("Pkg", "contents", "images", "1920x1080.png")}],
                             "protected")

    def test_protected_package_metadata(self):
        self.assert_rejected([{"op": "trash", "from": self.path("Pkg", "metadata.json")}], "protected")

    def test_protected_dynamic_wallpaper(self):
        self.assert_rejected([{"op": "trash", "from": self.path("Dynamic-Wallpapers", "Dark", "dyn.png")}],
                             "protected")

    def test_exists(self):
        self.assert_rejected([{"op": "move", "from": self.path("copies", "base_copy.jpg"),
                               "to": self.path("hyprland_wallpapers", "base.jpg")}], "exists")

    def test_two_ops_same_target(self):
        self.assert_rejected([
            {"op": "move", "from": self.path("copies", "base_copy.jpg"), "to": self.path("new", "x.jpg")},
            {"op": "move", "from": self.path("hyprland_wallpapers", "small.png"), "to": self.path("new", "x.jpg")},
        ], "exists", index=0)

    def test_chain(self):
        self.assert_rejected([
            {"op": "rename", "from": self.path("hyprland_wallpapers", "small.png"),
             "to": self.path("hyprland_wallpapers", "middle.png")},
            {"op": "trash", "from": self.path("hyprland_wallpapers", "middle.png")},
        ], "chain", index=1)

    def test_bad_name_hidden(self):
        self.assert_rejected([{"op": "rename", "from": self.path("hyprland_wallpapers", "small.png"),
                               "to": self.path("hyprland_wallpapers", ".hidden.png")}], "bad-name")

    def test_bad_name_extension_change(self):
        self.assert_rejected([{"op": "rename", "from": self.path("hyprland_wallpapers", "small.png"),
                               "to": self.path("hyprland_wallpapers", "small.jpg")}], "bad-name")

    def test_bad_name_empty_basename(self):
        self.assert_rejected([{"op": "move", "from": self.path("hyprland_wallpapers", "small.png"),
                               "to": self.path("sub") + os.sep}], "bad-name")

    def test_valid_extension_case_change_is_allowed(self):
        plan = self.write_plan([{"op": "rename", "from": self.path("hyprland_wallpapers", "small.png"),
                                 "to": self.path("hyprland_wallpapers", "small.PNG")}])
        self.run_cli("apply", plan, expect=0)
        self.assertTrue(os.path.exists(self.path("hyprland_wallpapers", "small.PNG")))

    def test_one_bad_op_blocks_the_good_ones(self):
        self.assert_rejected([
            {"op": "trash", "from": self.path("copies", "base_copy.jpg")},
            {"op": "trash", "from": self.path("Pkg", "metadata.json")},
        ], "protected", index=1)

    def test_bad_plan_exits_2(self):
        plan = os.path.join(self.base, "bad.json")
        with open(plan, "w", encoding="utf-8") as handle:
            handle.write("[1, 2]")
        self.run_cli("apply", plan, expect=2)
        self.assertEqual(tree_snapshot(self.root), self.before)


class UndoTests(FixtureTestCase):
    def setUp(self):
        super().setUp()
        self.scan()

    def test_undo_restores_exact_tree(self):
        before = tree_snapshot(self.root)
        plan = self.write_plan([
            {"op": "trash", "from": self.path("copies", "base_copy.jpg")},
            {"op": "move", "from": self.path("hyprland_wallpapers", "small.png"),
             "to": self.path("lowres", "small.png")},
            {"op": "rename", "from": self.path("hyprland_wallpapers", "dark.png"),
             "to": self.path("hyprland_wallpapers", "night-01.png")},
        ])
        self.run_cli("apply", plan)
        self.assertNotEqual(tree_snapshot(self.root), before)
        result = self.run_cli("undo")
        lines = result.stdout.splitlines()
        self.assertIn(f"restored {self.path('copies', 'base_copy.jpg')}", lines)
        self.assertTrue(lines[-1].startswith("undone "))
        self.assertEqual(tree_snapshot(self.root), before)
        journal = lines[-1][len("undone "):]
        self.assertTrue(os.path.exists(journal + ".undone"))
        self.assertEqual(os.listdir(os.path.join(self.env["XDG_DATA_HOME"], "Trash", "files")), [])
        restored = os.listdir(os.path.join(self.state, "restored-trashinfo"))
        self.assertEqual(len(restored), 1)

    def test_undo_skips_undone_journal_and_reports_nothing_left(self):
        plan = self.write_plan([{"op": "move", "from": self.path("hyprland_wallpapers", "small.png"),
                                 "to": self.path("lowres", "small.png")}])
        self.run_cli("apply", plan)
        self.run_cli("undo")
        result = self.run_cli("undo", expect=2)
        self.assertIn("nothing to undo", result.stderr)

    def test_undo_refuses_when_original_path_is_reoccupied(self):
        plan = self.write_plan([{"op": "move", "from": self.path("hyprland_wallpapers", "small.png"),
                                 "to": self.path("lowres", "small.png")}])
        self.run_cli("apply", plan)
        magick("-size", "10x10", "xc:red", self.path("hyprland_wallpapers", "small.png"))
        before = tree_snapshot(self.root)
        result = self.run_cli("undo", expect=3)
        self.assertIn("error 0 exists", result.stdout.splitlines())
        self.assertEqual(tree_snapshot(self.root), before)
        self.assertFalse(os.path.exists(self.path("hyprland_wallpapers", "small.png.undone")))

    def test_mid_way_failure_rewrites_journal_and_second_undo_finishes(self):
        before = tree_snapshot(self.root)
        plan = self.write_plan([
            {"op": "move", "from": self.path("hyprland_wallpapers", "small.png"),
             "to": self.path("lowres", "small.png")},
            {"op": "rename", "from": self.path("hyprland_wallpapers", "dark.png"),
             "to": self.path("hyprland_wallpapers", "night-01.png")},
            {"op": "trash", "from": self.path("copies", "base_copy.jpg")},
        ])
        journal_path = self.run_cli("apply", plan).stdout.splitlines()[-1][len("journal "):]
        with open(journal_path, encoding="utf-8") as handle:
            original = json.load(handle)

        # Undo walks in reverse: trash (index 2) is restored, rename (1) is reversed, then the move (0) fails.
        real_undo_moves = organize.undo_moves
        calls = []

        def failing_second_move(op):
            calls.append(op)
            if len(calls) == 2:
                raise organize.OpFailed("restore-failed")
            real_undo_moves(op)

        stdout = io.StringIO()
        with mock.patch.dict(os.environ, {"XDG_DATA_HOME": self.env["XDG_DATA_HOME"]}), \
                mock.patch.object(organize, "undo_moves", failing_second_move), redirect_stdout(stdout):
            code = organize.main(["--root", self.root, "--cache", self.cache, "--state-dir", self.state,
                                  "undo", journal_path])
        self.assertEqual(code, 4)
        self.assertIn("error 0 restore-failed", stdout.getvalue().splitlines())
        self.assertFalse(os.path.exists(journal_path + ".undone"))
        self.assertTrue(os.path.exists(self.path("copies", "base_copy.jpg")))
        self.assertTrue(os.path.exists(self.path("hyprland_wallpapers", "dark.png")))
        self.assertTrue(os.path.exists(self.path("lowres", "small.png")))
        self.assertEqual(len(os.listdir(os.path.join(self.state, "restored-trashinfo"))), 1)

        with open(journal_path, encoding="utf-8") as handle:
            partial = json.load(handle)
        self.assertTrue(partial["partiallyUndone"])
        self.assertEqual(partial["root"], original["root"])
        self.assertEqual(partial["created"], original["created"])
        self.assertEqual(partial["ops"], original["ops"][:1])

        result = self.run_cli("undo", journal_path)
        self.assertTrue(result.stdout.splitlines()[-1].startswith("undone "))
        self.assertEqual(tree_snapshot(self.root), before)
        self.assertTrue(os.path.exists(journal_path + ".undone"))


class ModuleHelpers(unittest.TestCase):
    def test_no_remove_or_rmtree_in_script(self):
        source = SCRIPT.read_text(encoding="utf-8")
        self.assertNotIn("os.remove", source)
        self.assertNotIn("os.unlink", source)
        self.assertNotIn("rmtree", source)
        self.assertNotIn("shutil.move", source)


if __name__ == "__main__":
    unittest.main()
