#!/usr/bin/env python3
"""Wallpaper library scan, duplicate report, and reversible apply/undo for the Quickshell organizer.

Commands: scan | report | apply PLAN.json | undo [JOURNAL]. Stdout is the protocol, stderr is for humans.
"""

import argparse
import bisect
import collections
import colorsys
import concurrent.futures
import datetime
import hashlib
import json
import os
import shutil
import subprocess
import sys
import urllib.parse


DEFAULT_ROOT = "/usr/share/wallpapers"
DEFAULT_CACHE = os.path.expanduser("~/.cache/quickshell/wallpaper-organizer/index.json")
DEFAULT_STATE_DIR = os.path.expanduser("~/.local/state/quickshell/wallpaper-organizer")
IMAGE_SUFFIXES = (".jpg", ".jpeg", ".png", ".webp")
SCREEN_SIZE = (1920, 1080)
CACHE_VERSION = 1
OP_KINDS = ("trash", "move", "rename")

DARK_L = 0.22
LIGHT_L = 0.55
MONO_S = 0.12
VIVID_S = 0.55
PASTEL_L = 0.50
PASTEL_S = (0.12, 0.40)
HUE_DOMINANT = 0.35
NEAR_DUPE_MAX = 6

HUE_NAMES = ("red", "orange", "yellow", "green", "cyan", "blue", "purple", "pink")
# Start degree of families 1..7; red starts at 345 and wraps past 0 (index 8 maps back to red).
HUE_EDGES = (15, 45, 70, 165, 200, 255, 290, 345)
WARM_HUES = ("red", "orange", "yellow")
COOL_HUES = ("cyan", "blue")
VIOLET_HUES = ("purple", "pink")

QUARTER_TURN_ORIENTATIONS = ("LeftTop", "RightTop", "RightBottom", "LeftBottom")
GRAY_STEPS = ["-colorspace", "gray", "-resize", "9x8!", "-depth", "8", "gray:-"]
RGB_STEPS = ["-resize", "32x32!", "-depth", "8", "rgb:-"]
GRAY_BYTES = 9 * 8
RGB_BYTES = 32 * 32 * 3


class AnalysisError(Exception):
    pass


class OpFailed(Exception):
    def __init__(self, reason):
        super().__init__(reason)
        self.reason = reason


def run_magick(args):
    result = subprocess.run(["magick", *args], capture_output=True)
    if result.returncode != 0:
        raise AnalysisError("magick")
    return result.stdout


def read_size(path):
    # -ping reads only the header (about 7 ms against 40-160 ms for a full read); the orientation
    # decides whether the stored width and height are swapped for display.
    text = run_magick(["identify", "-ping", "-format", "%w %h %[orientation]", path + "[0]"])
    width, height, orientation = text.decode("ascii", "replace").split()
    if orientation in QUARTER_TURN_ORIENTATIONS:
        width, height = height, width
    return int(width), int(height)


def read_raw(path, steps, expected):
    data = run_magick([
        "-define", "jpeg:size=256x256", path + "[0]",
        "-auto-orient", "-thumbnail", "256x256!", *steps,
    ])
    if len(data) != expected:
        raise AnalysisError("raw-size")
    return data


def file_md5(path):
    digest = hashlib.md5()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def dhash_hex(gray):
    bits = 0
    for row in range(8):
        for col in range(8):
            left = gray[row * 9 + col]
            right = gray[row * 9 + col + 1]
            bits = (bits << 1) | (left > right)
    return format(bits, "016x")


def hue_family(degrees):
    return bisect.bisect_right(HUE_EDGES, degrees) % len(HUE_NAMES)


def colour_stats(rgb):
    lightness_sum = 0.0
    saturation_sum = 0.0
    hue_hist = [0.0] * len(HUE_NAMES)
    count = len(rgb) // 3
    for offset in range(0, len(rgb), 3):
        hue, light, sat = colorsys.rgb_to_hls(rgb[offset] / 255, rgb[offset + 1] / 255, rgb[offset + 2] / 255)
        lightness_sum += light
        saturation_sum += sat
        hue_hist[hue_family(hue * 360)] += sat
    total = sum(hue_hist)
    if total > 0:
        hue_hist = [value / total for value in hue_hist]
    return {
        "lightness": lightness_sum / count,
        "saturation": saturation_sum / count,
        "hueHist": hue_hist,
    }


def broken_entry(size, mtime_ns):
    return {
        "size": size, "mtime_ns": mtime_ns, "broken": True,
        "w": None, "h": None, "md5": None, "dhash": None,
        "lightness": None, "saturation": None, "hueHist": None,
    }


def analyse_file(path, size, mtime_ns):
    try:
        width, height = read_size(path)
        gray = read_raw(path, GRAY_STEPS, GRAY_BYTES)
        rgb = read_raw(path, RGB_STEPS, RGB_BYTES)
        md5 = file_md5(path)
    except (AnalysisError, OSError, ValueError):
        return broken_entry(size, mtime_ns)
    entry = {"size": size, "mtime_ns": mtime_ns, "broken": False,
             "w": width, "h": height, "md5": md5, "dhash": dhash_hex(gray)}
    entry.update(colour_stats(rgb))
    return entry


def list_images(root):
    found = []
    for folder, _dirs, files in os.walk(root):
        for name in files:
            if name.lower().endswith(IMAGE_SUFFIXES):
                found.append(os.path.join(folder, name))
    return sorted(found)


def load_cache(path):
    try:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or data.get("version") != CACHE_VERSION:
        return None
    return data


def write_json_atomic(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    temp_path = path + ".tmp"
    with open(temp_path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=1, ensure_ascii=False)
    os.replace(temp_path, path)


def write_cache(path, root, entries):
    write_json_atomic(path, {"version": CACHE_VERSION, "root": root, "entries": entries})


def progress(done, total):
    if done % 20 == 0 or done == total:
        print(f"progress {done} {total}", flush=True)


def check_scan_prerequisites(root):
    if not os.path.isdir(root):
        print(f"root missing: {root}", file=sys.stderr)
        return False
    if shutil.which("magick") is None:
        print("magick not found in PATH", file=sys.stderr)
        return False
    return True


def stat_or_none(path):
    try:
        return os.stat(path)
    except OSError:
        return None


def scan(args):
    if not check_scan_prerequisites(args.root):
        return 2
    cache = load_cache(args.cache)
    old_entries = cache["entries"] if cache else {}
    images = list_images(args.root)
    total = len(images)
    entries = {}
    pending = []
    done = 0
    for path in images:
        stat = stat_or_none(path)
        if stat is None:
            total -= 1
            continue
        old = old_entries.get(path)
        if old is not None and old.get("size") == stat.st_size and old.get("mtime_ns") == stat.st_mtime_ns:
            entries[path] = old
            done += 1
            progress(done, total)
        else:
            pending.append((path, stat.st_size, stat.st_mtime_ns))
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = {pool.submit(analyse_file, *item): item[0] for item in pending}
        for future in concurrent.futures.as_completed(futures):
            entries[futures[future]] = future.result()
            done += 1
            progress(done, total)
    for path, entry in old_entries.items():
        if path not in entries and os.path.isfile(path):
            entries[path] = entry
    write_cache(args.cache, args.root, entries)
    print(f"analysed {len(pending)}", flush=True)
    print(f"done {total}", flush=True)
    return 0


def is_under(path, root):
    return path.startswith(root.rstrip("/") + "/")


def inside_package(path, root):
    folder = os.path.dirname(path)
    while len(folder) > len(root) and folder.startswith(root):
        if os.path.isdir(os.path.join(folder, "contents", "images")):
            return True
        folder = os.path.dirname(folder)
    return False


def is_protected(path, root):
    rel = os.path.relpath(path, root)
    if "Dynamic-Wallpapers" in rel.split(os.sep)[:-1]:
        return True
    if "/contents/images/" in "/" + rel:
        return True
    return inside_package(path, root)


def tone_tag(light):
    if light < DARK_L:
        return "dark"
    if light > LIGHT_L:
        return "light"
    return "mid"


def saturation_tag(sat, light):
    if sat < MONO_S:
        return "mono"
    if sat > VIVID_S:
        return "vivid"
    if light > PASTEL_L and PASTEL_S[0] <= sat <= PASTEL_S[1]:
        return "pastel"
    return None


def dominant_hue(record):
    hist = record["hueHist"]
    index = max(range(len(hist)), key=hist.__getitem__)
    if hist[index] >= HUE_DOMINANT:
        return HUE_NAMES[index]
    return None


def aspect_tag(width, height):
    ratio = width / height
    if ratio < 1:
        return "portrait"
    if 1.55 <= ratio <= 1.65:
        return "16:10"
    if 1.73 <= ratio <= 1.82:
        return "16:9"
    if ratio > 1.9:
        return "ultrawide"
    return None


def resolution_tag(width):
    if width >= 3840:
        return "4k"
    if width >= 2560:
        return "qhd"
    if width >= 1920:
        return "fhd"
    return "low"


def auto_tags(record):
    tags = [tone_tag(record["lightness"])]
    tags.append(saturation_tag(record["saturation"], record["lightness"]))
    tags.append(dominant_hue(record))
    tags.append(aspect_tag(record["w"], record["h"]))
    tags.append(resolution_tag(record["w"]))
    return [tag for tag in tags if tag is not None]


def proposed_folder(record):
    tags = record["autoTags"]
    hue = dominant_hue(record)
    if "mono" in tags:
        return "Mono"
    if "dark" in tags:
        return "Night"
    if "pastel" in tags:
        return "Pastel"
    if hue in WARM_HUES:
        return "Warm"
    if hue == "green":
        return "Green"
    if hue in COOL_HUES:
        return "Cool"
    if hue in VIOLET_HUES:
        return "Violet"
    return "Mixed"


def build_record(path, entry, root):
    rel = os.path.relpath(path, root)
    record = {
        "path": path,
        "name": os.path.basename(path),
        "folder": os.path.dirname(rel),
        "w": entry["w"],
        "h": entry["h"],
        "size": entry["size"],
        "md5": entry["md5"],
        "dhash": entry["dhash"],
        "lightness": entry["lightness"],
        "saturation": entry["saturation"],
        "hueHist": entry["hueHist"],
        "broken": entry["broken"],
        "protected": is_protected(path, root),
        "autoTags": [],
        "proposedFolder": None,
    }
    if not record["broken"]:
        record["autoTags"] = auto_tags(record)
        if not record["protected"]:
            record["proposedFolder"] = proposed_folder(record)
    return record


def exact_duplicates(records):
    groups = {}
    for record in records:
        if record["md5"] is not None:
            groups.setdefault(record["md5"], []).append(record)
    result = []
    for members in groups.values():
        if len(members) < 2:
            continue
        # Protected copies are never trashed, so when one exists it is the keeper.
        keeper_pool = [record for record in members if record["protected"]] or members
        keeper = min(keeper_pool, key=lambda record: (len(record["path"]), record["path"]))
        others = sorted(record["path"] for record in members
                        if record is not keeper and not record["protected"])
        if others:
            result.append({"keep": keeper["path"], "others": others})
    return sorted(result, key=lambda group: group["keep"])


def hamming(first, second):
    return (int(first, 16) ^ int(second, 16)).bit_count()


def near_duplicates(records):
    usable = [record for record in records if not record["broken"]]
    pairs = []
    for index, left in enumerate(usable):
        for right in usable[index + 1:]:
            if left["md5"] == right["md5"]:
                continue
            # Neither side could be trashed, so there is nothing to decide.
            if left["protected"] and right["protected"]:
                continue
            distance = hamming(left["dhash"], right["dhash"])
            if distance <= NEAR_DUPE_MAX:
                pairs.append({"a": left["path"], "b": right["path"], "distance": distance})
    pairs.sort(key=lambda pair: (pair["distance"], pair["a"], pair["b"]))
    return pairs


def report(args):
    cache = load_cache(args.cache)
    if cache is None:
        print(f"no cache at {args.cache}; run scan first", file=sys.stderr)
        return 2
    entries = cache["entries"]
    records = [build_record(path, entries[path], args.root)
               for path in sorted(entries) if is_under(path, args.root)]
    # Protected files can't be trashed, so listing them as clean-up candidates only offers a dead end.
    low_res = [record["path"] for record in records
               if not record["broken"] and not record["protected"]
               and (record["w"] < SCREEN_SIZE[0] or record["h"] < SCREEN_SIZE[1])]
    output = {
        "root": args.root,
        "screen": list(SCREEN_SIZE),
        "count": len(records),
        "images": records,
        "exactDupes": exact_duplicates(records),
        "nearDupes": near_duplicates(records),
        "lowRes": low_res,
        "broken": [record["path"] for record in records if record["broken"] and not record["protected"]],
    }
    print(json.dumps(output, indent=2, ensure_ascii=False))
    return 0


def inside_root(path, root):
    return os.path.realpath(path).startswith(os.path.realpath(root).rstrip("/") + "/")


def is_protected_real(path, root):
    return is_protected(os.path.realpath(path), os.path.realpath(root))


def valid_name(target, source):
    name = os.path.basename(target)
    if name == "" or name.startswith("."):
        return False
    source_ext = os.path.splitext(os.path.basename(source))[1].lower()
    return os.path.splitext(name)[1].lower() == source_ext


def apply_op_problem(op, root, target_counts, source_counts):
    if not isinstance(op, dict) or op.get("op") not in OP_KINDS:
        return "bad-op"
    source = op.get("from")
    if not isinstance(source, str) or not os.path.isabs(source):
        return "outside-root"
    target = None
    if op["op"] != "trash":
        target = op.get("to")
        if not isinstance(target, str) or not os.path.isabs(target):
            return "outside-root"
    if source in target_counts or source_counts[source] > 1:
        return "chain"
    if not os.path.lexists(source):
        return "missing"
    if not inside_root(source, root) or (target is not None and not inside_root(target, root)):
        return "outside-root"
    if is_protected_real(source, root) or (target is not None and is_protected_real(target, root)):
        return "protected"
    if target is not None:
        if os.path.lexists(target) or target_counts[target] > 1:
            return "exists"
        if not valid_name(target, source):
            return "bad-name"
    return None


def find_apply_errors(ops, root):
    target_counts = collections.Counter(op.get("to") for op in ops
                                        if isinstance(op, dict) and op.get("op") != "trash")
    source_counts = collections.Counter(op.get("from") for op in ops if isinstance(op, dict))
    errors = []
    for index, op in enumerate(ops):
        reason = apply_op_problem(op, root, target_counts, source_counts)
        if reason is not None:
            errors.append((index, reason))
    return errors


def mount_point(path):
    current = os.path.dirname(os.path.realpath(path))
    device = os.stat(current).st_dev
    while current != "/":
        parent = os.path.dirname(current)
        if os.stat(parent).st_dev != device:
            break
        current = parent
    return current


def trash_candidates(path):
    data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    candidates = [(os.path.join(data_home, "Trash"), "/")]
    mount = mount_point(path)
    if mount != "/":
        candidates.append((os.path.join(mount, ".Trash-%d" % os.getuid()), mount))
    return candidates


def read_trash_info(path):
    trashed_path = None
    date = ""
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            for line in handle:
                if line.startswith("Path="):
                    trashed_path = urllib.parse.unquote(line[len("Path="):].rstrip("\r\n"))
                elif line.startswith("DeletionDate="):
                    date = line[len("DeletionDate="):].strip()
    except OSError:
        return None, ""
    return trashed_path, date


def find_trash_info(original, candidates):
    best_name = None
    best_date = ""
    wanted = os.path.normpath(original)
    for trash_dir, base in candidates:
        info_dir = os.path.join(trash_dir, "info")
        if not os.path.isdir(info_dir):
            continue
        for name in os.listdir(info_dir):
            if not name.endswith(".trashinfo"):
                continue
            trashed_path, date = read_trash_info(os.path.join(info_dir, name))
            if trashed_path is None:
                continue
            if os.path.normpath(os.path.join(base, trashed_path)) != wanted:
                continue
            if best_name is None or date > best_date:
                best_name = name
                best_date = date
    return best_name


def trash_path(source):
    result = subprocess.run(["gio", "trash", source], capture_output=True)
    if result.returncode != 0:
        raise OpFailed("trash-failed")
    info_name = find_trash_info(source, trash_candidates(source))
    return {"op": "trash", "from": source, "trashInfo": info_name}


def move_path(kind, source, target):
    os.makedirs(os.path.dirname(target), exist_ok=True)
    try:
        os.rename(source, target)
    except OSError:
        raise OpFailed("move-failed")
    return {"op": kind, "from": source, "to": target}


def run_apply_op(op):
    if op["op"] == "trash":
        return trash_path(op["from"])
    return move_path(op["op"], op["from"], op["to"])


def unique_path(path):
    candidate = path
    counter = 2
    while os.path.exists(candidate):
        stem, extension = os.path.splitext(path)
        candidate = f"{stem}-{counter}{extension}"
        counter += 1
    return candidate


def write_journal(state_dir, root, executed):
    now = datetime.datetime.now()
    path = unique_path(os.path.join(state_dir, "journal-" + now.strftime("%Y%m%d-%H%M%S") + ".json"))
    write_json_atomic(path, {"root": root, "created": now.isoformat(timespec="seconds"), "ops": executed})
    return path


def rekey_entries(entries, old, new):
    prefix = old + "/"
    for key in list(entries):
        if key == old:
            entries[new] = entries.pop(key)
        elif key.startswith(prefix):
            entries[new + key[len(old):]] = entries.pop(key)


def drop_entries(entries, path):
    prefix = path + "/"
    for key in list(entries):
        if key == path or key.startswith(prefix):
            entries.pop(key)


def update_cache(args, moves, removed):
    cache = load_cache(args.cache)
    if cache is None:
        return
    entries = cache["entries"]
    for old, new in moves:
        rekey_entries(entries, old, new)
    for path in removed:
        drop_entries(entries, path)
    write_cache(args.cache, args.root, entries)


def apply_plan(args):
    try:
        with open(args.plan, encoding="utf-8") as handle:
            plan = json.load(handle)
    except (OSError, ValueError) as error:
        print(f"bad plan: {error}", file=sys.stderr)
        return 2
    ops = plan.get("ops") if isinstance(plan, dict) else None
    if not isinstance(ops, list):
        print('bad plan: expected {"ops": [...]}', file=sys.stderr)
        return 2
    errors = find_apply_errors(ops, args.root)
    if errors:
        for index, reason in errors:
            print(f"error {index} {reason}")
        return 3
    executed = []
    output = []
    failure = None
    for index, op in enumerate(ops):
        try:
            record = run_apply_op(op)
        except OpFailed as error:
            failure = (index, error.reason)
            break
        executed.append(record)
        if record["op"] == "trash":
            output.append(f"trashed {record['from']}")
        else:
            output.append(f"map {record['from']}\t{record['to']}")
    journal = None
    if executed:
        journal = write_journal(args.state_dir, args.root, executed)
        moves = [(record["from"], record["to"]) for record in executed if record["op"] != "trash"]
        removed = [record["from"] for record in executed if record["op"] == "trash"]
        update_cache(args, moves, removed)
    for line in output:
        print(line)
    if failure is not None:
        print(f"error {failure[0]} {failure[1]}")
    if journal is not None:
        print(f"journal {journal}")
    return 4 if failure is not None else 0


def newest_unundone_journal(state_dir):
    if not os.path.isdir(state_dir):
        return None
    candidates = []
    for name in os.listdir(state_dir):
        path = os.path.join(state_dir, name)
        if not (name.startswith("journal-") and name.endswith(".json")):
            continue
        if os.path.exists(path + ".undone"):
            continue
        candidates.append((os.stat(path).st_mtime_ns, path))
    if not candidates:
        return None
    return max(candidates)[1]


def trash_info_location(info_name, original):
    name = info_name[:-len(".trashinfo")]
    for trash_dir, _base in trash_candidates(original):
        info_path = os.path.join(trash_dir, "info", info_name)
        if os.path.isfile(info_path) and os.path.lexists(os.path.join(trash_dir, "files", name)):
            return trash_dir, name
    return None, None


class OverlayState:
    """Existence of paths as they will be after the ops validated so far (chains undo in reverse)."""

    def __init__(self):
        self.overrides = {}

    def exists(self, path):
        if path in self.overrides:
            return self.overrides[path]
        return os.path.lexists(path)

    def set(self, path, present):
        self.overrides[path] = present


def undo_op_problem(op, root, state):
    if not isinstance(op, dict):
        return "bad-op"
    source = op.get("from")
    if not isinstance(source, str) or not os.path.isabs(source):
        return "outside-root"
    if op.get("op") == "trash":
        info_name = op.get("trashInfo")
        if not info_name:
            return "missing"
        trash_dir, _name = trash_info_location(info_name, source)
        if trash_dir is None:
            return "missing"
        if state.exists(source):
            return "exists"
        if not inside_root(source, root):
            return "outside-root"
        state.set(source, True)
        return None
    if op.get("op") not in ("move", "rename"):
        return "bad-op"
    target = op.get("to")
    if not isinstance(target, str) or not os.path.isabs(target):
        return "outside-root"
    if not state.exists(target):
        return "missing"
    if state.exists(source):
        return "exists"
    if not inside_root(source, root) or not inside_root(target, root):
        return "outside-root"
    state.set(target, False)
    state.set(source, True)
    return None


def find_undo_errors(ops, root):
    state = OverlayState()
    errors = []
    for index in reversed(range(len(ops))):
        reason = undo_op_problem(ops[index], root, state)
        if reason is not None:
            errors.append((index, reason))
    return errors


def park_trash_info(state_dir, info_name):
    parked_dir = os.path.join(state_dir, "restored-trashinfo")
    os.makedirs(parked_dir, exist_ok=True)
    return unique_path(os.path.join(parked_dir, info_name))


def restore_trashed(op):
    source = op["from"]
    trash_dir, name = trash_info_location(op["trashInfo"], source)
    if trash_dir is None:
        raise OpFailed("missing")
    info_path = os.path.join(trash_dir, "info", op["trashInfo"])
    files_path = os.path.join(trash_dir, "files", name)
    os.makedirs(os.path.dirname(source), exist_ok=True)
    try:
        os.rename(files_path, source)
    except OSError:
        raise OpFailed("restore-failed")
    return info_path


def undo_moves(op):
    try:
        os.makedirs(os.path.dirname(op["from"]), exist_ok=True)
        os.rename(op["to"], op["from"])
    except OSError:
        raise OpFailed("restore-failed")


def undo(args):
    journal_path = args.journal or newest_unundone_journal(args.state_dir)
    if journal_path is None or not os.path.isfile(journal_path):
        print("nothing to undo", file=sys.stderr)
        return 2
    try:
        with open(journal_path, encoding="utf-8") as handle:
            journal = json.load(handle)
    except (OSError, ValueError) as error:
        print(f"bad journal: {error}", file=sys.stderr)
        return 2
    root = journal["root"]
    ops = journal["ops"]
    errors = find_undo_errors(ops, root)
    if errors:
        for index, reason in errors:
            print(f"error {index} {reason}")
        return 3
    output = []
    moves = []
    removed_info = []
    failure = None
    for index in reversed(range(len(ops))):
        op = ops[index]
        try:
            if op["op"] == "trash":
                removed_info.append(restore_trashed(op))
                output.append(f"restored {op['from']}")
            else:
                undo_moves(op)
                moves.append((op["to"], op["from"]))
                output.append(f"map {op['to']}\t{op['from']}")
        except OpFailed as error:
            failure = (index, error.reason)
            break
    if failure is not None:
        # Ops above the failing index were reversed; the failing op and everything below it still stand.
        journal["ops"] = ops[:failure[0] + 1]
        journal["partiallyUndone"] = True
        write_json_atomic(journal_path, journal)
    for info_path in removed_info:
        os.makedirs(args.state_dir, exist_ok=True)
        os.replace(info_path, park_trash_info(args.state_dir, os.path.basename(info_path)))
    if moves:
        update_cache(args, moves, [])
    for line in output:
        print(line)
    if failure is not None:
        print(f"error {failure[0]} {failure[1]}")
        return 4
    open(journal_path + ".undone", "a", encoding="utf-8").close()
    print(f"undone {journal_path}")
    return 0


def parse_args(argv):
    parser = argparse.ArgumentParser(description="Wallpaper library organizer backend.")
    parser.add_argument("--root", default=DEFAULT_ROOT)
    parser.add_argument("--cache", default=DEFAULT_CACHE)
    parser.add_argument("--state-dir", default=DEFAULT_STATE_DIR)
    commands = parser.add_subparsers(dest="command", required=True)
    scan_parser = commands.add_parser("scan")
    scan_parser.add_argument("--jobs", type=int, default=8)
    commands.add_parser("report")
    apply_parser = commands.add_parser("apply")
    apply_parser.add_argument("plan")
    undo_parser = commands.add_parser("undo")
    undo_parser.add_argument("journal", nargs="?")
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    args.root = os.path.normpath(os.path.abspath(args.root))
    args.cache = os.path.abspath(os.path.expanduser(args.cache))
    args.state_dir = os.path.abspath(os.path.expanduser(args.state_dir))
    handlers = {"scan": scan, "report": report, "apply": apply_plan, "undo": undo}
    return handlers[args.command](args)


if __name__ == "__main__":
    sys.exit(main())
