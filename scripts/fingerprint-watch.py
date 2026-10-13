#!/usr/bin/env python3
"""Passively watch system-bus fprintd verification requests."""

import json
import os
import re
import signal
import sys
import time


FPRINT = "net.reactivated.Fprint"
FPRINT_DEVICE = "net.reactivated.Fprint.Device"
DBUS = "org.freedesktop.DBus"
DBUS_PATH = "/org/freedesktop/DBus"
DBUS_IFACE = "org.freedesktop.DBus"
PROPERTIES = "org.freedesktop.DBus.Properties"
PAM_LINE = re.compile(r"^\s*[^#\s]+\s+[^#\s]+\s+pam_fprintd\.so\b(.*)$")
CONTROL = re.compile(r"[\x00-\x1f\x7f-\x9f]")


def tty_name(tty_nr):
    """Format Linux's encoded tty number for the common terminal devices."""
    value = int(tty_nr)
    if value == 0:
        return ""
    major = (value >> 8) & 0xfff
    minor = (value & 0xff) | ((value >> 12) & 0xfff00)
    if major == 136:
        return f"pts/{minor}"
    if major == 4:
        return f"tty{minor}"
    return ""


def parse_pam_fprintd(text):
    for line in text.splitlines():
        match = PAM_LINE.match(line)
        if not match:
            continue
        options = dict(re.findall(r"(?:^|\s)(timeout|max-tries|max_tries)=([^\s]+)", match.group(1)))
        try:
            timeout_ms = max(1, int(options.get("timeout", "30"))) * 1000
        except ValueError:
            timeout_ms = 30000
        try:
            tries = max(1, int(options.get("max-tries", options.get("max_tries", "3"))))
        except ValueError:
            tries = 3
        return timeout_ms, tries
    return 30000, 3


def pam_service_for(comm):
    if comm == "sudo":
        return "sudo"
    if comm == "su":
        return "su"
    if comm in ("pkexec", "polkit-agent-he"):
        return "polkit-1"
    return None


def format_command(cmdline_bytes):
    parts = [part.decode("utf-8", "replace") for part in cmdline_bytes.split(b"\0") if part]
    value = CONTROL.sub(" ", " ".join(parts))
    if len(value) > 96:
        return value[:95] + "…"
    return value


def is_trusted(comm, real_uid, my_uid):
    return comm in {"sudo", "su", "pkexec", "polkit-agent-he"} and real_uid in (my_uid, 0)


def serial_of(name):
    match = re.fullmatch(r":(\d+)\.(\d+)", name or "")
    return (int(match.group(1)), int(match.group(2))) if match else (-1, -1)


def select_requester(candidates, skip_pids, my_uid):
    """Select a requester from complete candidate metadata, in priority order."""
    skipped = set(skip_pids)
    usable = [candidate for candidate in candidates
              if candidate["pid"] is not None and candidate["pid"] not in skipped]

    def newest(items):
        selected = max(items, key=lambda candidate: serial_of(candidate["name"]), default=None)
        return (selected["name"], selected["pid"]) if selected else None

    recent = [candidate for candidate in usable if candidate["age"] is not None]
    selected = newest(candidate for candidate in recent if candidate["age"] <= 3)
    if selected:
        return selected
    trusted = [candidate for candidate in usable
               if is_trusted(candidate["comm"], candidate["real_uid"], my_uid)
               and not candidate["has_children"]]
    selected = newest(trusted)
    if selected:
        return selected
    return newest(candidate for candidate in recent if candidate["age"] <= 10)


def process_has_children(pid):
    try:
        with open(f"/proc/{pid}/task/{pid}/children", encoding="ascii") as handle:
            return bool(handle.read().strip())
    except OSError:
        return None


def classify_no_match(touched, present_supported, elapsed_ms, timeout_ms,
                      cancel_requested, requester_alive):
    if cancel_requested or not requester_alive:
        return "cancelled"
    if present_supported:
        if touched:
            return "mismatch"
        return "timeout" if elapsed_ms >= timeout_ms - 400 else "cancelled"
    return "timeout" if elapsed_ms >= timeout_ms - 400 else "mismatch"


def is_descendant(pid, ancestor, parent_of):
    current = int(pid)
    ancestor = int(ancestor)
    seen = set()
    while current > 0 and current not in seen:
        if current == ancestor:
            return True
        seen.add(current)
        current = parent_of(current)
    return False


def emit(value):
    try:
        print(json.dumps(value, separators=(",", ":")), flush=True)
    except BrokenPipeError:
        os._exit(0)


def read_proc(pid):
    """Return process metadata, or None when procfs no longer has this PID."""
    try:
        with open(f"/proc/{pid}/stat", encoding="utf-8") as handle:
            stat = handle.read()
        close = stat.rfind(")")
        fields = stat[close + 2:].split()
        ppid = int(fields[1])
        tty_nr = int(fields[4])
        start_time = int(fields[19])
        with open(f"/proc/{pid}/comm", encoding="utf-8") as handle:
            comm = handle.read().strip()
        with open(f"/proc/{pid}/cmdline", "rb") as handle:
            cmdline = handle.read()
        with open(f"/proc/{pid}/status", encoding="utf-8") as handle:
            status = handle.read()
        uid_line = next(line for line in status.splitlines() if line.startswith("Uid:"))
        real_uid = int(uid_line.split()[1])
        return {"pid": int(pid), "ppid": ppid, "tty_nr": tty_nr, "start_time": start_time,
                "comm": comm, "cmdline": cmdline, "real_uid": real_uid}
    except (OSError, ValueError, StopIteration, IndexError):
        return None


def proc_parent(pid):
    info = read_proc(pid)
    return info["ppid"] if info else 0


def process_origin(info):
    tty = tty_name(info["tty_nr"])
    if not tty:
        return ""
    current = info["ppid"]
    for _ in range(10):
        ancestor = read_proc(current) if current > 0 else None
        if ancestor is None:
            break
        if ancestor["tty_nr"] != info["tty_nr"]:
            return f"{ancestor['comm']} · {tty}"
        current = ancestor["ppid"]
    return tty


def pam_limits(comm):
    service = pam_service_for(comm)
    if service is None:
        return 30000, 3
    for path in (f"/etc/pam.d/{service}", f"/usr/lib/pam.d/{service}"):
        try:
            with open(path, encoding="utf-8", errors="replace") as handle:
                contents = handle.read()
            if any(PAM_LINE.match(line) for line in contents.splitlines()):
                return parse_pam_fprintd(contents)
        except OSError:
            continue
    return 30000, 3


def run_watcher():
    # Protocol tests import this file without initializing D-Bus.
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib

    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
    loop = GLib.MainLoop()
    started = time.monotonic()
    own_name = bus.get_unique_name()
    own_pid = os.getpid()
    parent_pid = os.getppid()
    names = {}
    request = None
    request_id = 0
    present_supported = False
    verify_owner_pid = None
    stdin_buffer = bytearray()

    def raw(member, args):
        elapsed = time.monotonic() - started
        print(f"raw {member} {args!r} t={elapsed:.3f}", file=sys.stderr, flush=True)

    def remember(name):
        if name and name.startswith(":"):
            names[name] = time.monotonic()
            cutoff = time.monotonic() - 120
            for old, seen in tuple(names.items()):
                if seen < cutoff:
                    del names[old]
            if len(names) > 256:
                for old, _ in sorted(names.items(), key=lambda item: item[1])[:-256]:
                    del names[old]

    def dbus_call(method, signature=None, args=()):
        variant = GLib.Variant(signature, args) if signature else None
        return bus.call_sync(DBUS, DBUS_PATH, DBUS_IFACE, method, variant, None,
                             Gio.DBusCallFlags.NONE, 1500, None).unpack()

    def pid_for_name(name):
        try:
            return int(dbus_call("GetConnectionUnixProcessID", "(s)", (name,))[0])
        except Exception:
            return None

    def current_names():
        try:
            return dbus_call("ListNames")[0]
        except Exception as exc:
            print(f"fingerprint-watch: ListNames: {exc}", file=sys.stderr, flush=True)
            return []

    def identify_requester():
        nonlocal verify_owner_pid
        try:
            owner = dbus_call("GetNameOwner", "(s)", (FPRINT,))[0]
            verify_owner_pid = pid_for_name(owner)
        except Exception:
            verify_owner_pid = -1
        now = time.monotonic()
        seen_candidates = {name: now - seen for name, seen in names.items()}

        def metadata_for(name, age, include_children=False):
            pid = pid_for_name(name)
            if pid is None or pid in (own_pid, verify_owner_pid):
                return None
            if is_descendant(pid, parent_pid, proc_parent):
                return None
            info = read_proc(pid)
            if info is None:
                return None
            has_children = process_has_children(pid) if include_children else None
            if include_children and has_children is None:
                return None
            return {"name": name, "serial": serial_of(name), "age": age, "pid": pid,
                    "comm": info["comm"], "real_uid": info["real_uid"],
                    "has_children": has_children}

        candidates = [candidate for name, age in seen_candidates.items()
                      if (candidate := metadata_for(name, age)) is not None]
        very_recent = [candidate for candidate in candidates
                       if candidate["age"] is not None and candidate["age"] <= 3]
        if very_recent:
            candidate = max(very_recent, key=lambda item: serial_of(item["name"]))
            return candidate["name"], candidate["pid"]

        # Existing bus connections have no appearance timestamp. Resolve the full
        # name list only after no very recent connection was selected.
        known = set(seen_candidates)
        for name in current_names():
            if not name.startswith(":") or name in known:
                continue
            candidate = metadata_for(name, None, True)
            if candidate is not None:
                candidates.append(candidate)
        complete = []
        for name, age in seen_candidates.items():
            candidate = metadata_for(name, age, True)
            if candidate is not None:
                complete.append(candidate)
        complete.extend(candidate for candidate in candidates if candidate["age"] is None)
        return select_requester(complete, set(), os.getuid())

    def requester_alive(item):
        info = read_proc(item["pid"]) if item and item.get("pid") else None
        return bool(info and info["start_time"] == item["start_time"])

    def remove_timer(key):
        source = request.get(key) if request else None
        if source:
            try:
                GLib.source_remove(source)
            except Exception:
                pass
            request[key] = None

    def end(reason):
        nonlocal request
        if request is None or request["ignored"]:
            request = None
            return
        remove_timer("retry_source")
        remove_timer("false_source")
        emit({"event": "end", "id": request["id"], "reason": reason})
        request = None

    def retry_expired():
        if request is None:
            return GLib.SOURCE_REMOVE
        request["retry_source"] = None
        end("exhausted" if request["remaining"] == 0 else "cancelled")
        return GLib.SOURCE_REMOVE

    def no_status_expired():
        if request is not None:
            request["false_source"] = None
            end("cancelled")
        return GLib.SOURCE_REMOVE

    def requester_data():
        selected = identify_requester()
        if selected is None:
            return None
        name, pid = selected
        info = read_proc(pid)
        if info is None:
            return None
        return name, info

    def start_attempt():
        nonlocal request, request_id
        now = time.monotonic()
        if request is not None:
            if request["retry_source"] is not None:
                if requester_alive(request):
                    remove_timer("retry_source")
                    request["attempt"] += 1
                    request["started"] = now
                    request["touched"] = False
                    if not request["ignored"]:
                        emit({"event": "resume", "id": request["id"], "attempt": request["attempt"]})
                    return
                end("cancelled")
            elif now - request["started"] < 0.2:
                return
            elif requester_alive(request):
                remove_timer("false_source")
                request["attempt"] += 1
                request["started"] = now
                request["touched"] = False
                if not request["ignored"]:
                    emit({"event": "resume", "id": request["id"], "attempt": request["attempt"]})
                return
            end("cancelled")
        found = requester_data()
        info = found[1] if found else None
        ignored = bool(info and is_descendant(info["pid"], parent_pid, proc_parent))
        request_id += 1
        comm = info["comm"] if info else ""
        command = format_command(info["cmdline"]) if info else ""
        origin = process_origin(info) if info else ""
        trusted = is_trusted(comm, info["real_uid"], os.getuid()) if info else False
        timeout_ms, tries = pam_limits(comm)
        request = {"id": request_id, "pid": info["pid"] if info else None,
                   "start_time": info["start_time"] if info else None,
                   "real_uid": info["real_uid"] if info else None,
                   "started": now, "attempt": 1, "timeout_ms": timeout_ms,
                   "tries": tries, "touched": False, "cancel_requested": False,
                   "ignored": ignored, "remaining": None, "retry_source": None,
                   "false_source": None}
        if not ignored:
            emit({"event": "request", "id": request_id, "pid": request["pid"], "comm": comm,
                  "command": command, "origin": origin, "trusted": trusted,
                  "timeoutMs": timeout_ms, "tries": tries, "attempt": 1})

    def verify_status(result, done):
        if request is None:
            return
        remove_timer("false_source")
        if result == "verify-match":
            if not request["ignored"]:
                emit({"event": "match", "id": request["id"]})
            end("cancelled") if request["ignored"] else clear_request()
        elif result == "verify-no-match" and done:
            elapsed = int((time.monotonic() - request["started"]) * 1000)
            reason = classify_no_match(request["touched"], present_supported, elapsed,
                                       request["timeout_ms"], request["cancel_requested"],
                                       requester_alive(request))
            if reason == "mismatch":
                remaining = max(0, request["tries"] - request["attempt"])
                request["remaining"] = remaining
                if not request["ignored"]:
                    emit({"event": "mismatch", "id": request["id"], "remaining": remaining})
                request["retry_source"] = GLib.timeout_add(1200, retry_expired)
            else:
                end(reason)
        elif result in ("verify-disconnected", "verify-unknown-error"):
            end("error")
        elif not done:
            if not request["ignored"]:
                emit({"event": "hint", "id": request["id"], "status": result})

    def clear_request():
        nonlocal request
        remove_timer("retry_source")
        remove_timer("false_source")
        request = None

    def on_signal(_connection, _sender, _path, interface, member, parameters):
        nonlocal present_supported
        unpacked = parameters.unpack()
        if interface == DBUS_IFACE and member == "NameOwnerChanged":
            name, old_owner, new_owner = unpacked
            if old_owner.startswith(":"):
                remember(old_owner)
            if new_owner.startswith(":"):
                remember(new_owner)
            return
        if interface == FPRINT_DEVICE:
            raw(member, unpacked)
            if member == "VerifyFingerSelected":
                start_attempt()
            elif member == "VerifyStatus" and len(unpacked) >= 2:
                verify_status(str(unpacked[0]), bool(unpacked[1]))
        elif interface == PROPERTIES and member == "PropertiesChanged":
            changed_iface, changed, _invalidated = unpacked
            if changed_iface != FPRINT_DEVICE:
                return
            raw(member, unpacked)
            if "finger-present" in changed:
                present_supported = present_supported or bool(changed["finger-present"])
                if request is not None and bool(changed["finger-present"]):
                    request["touched"] = True
            if "finger-needed" in changed:
                if bool(changed["finger-needed"]):
                    start_attempt()
                elif request is not None:
                    remove_timer("false_source")
                    request["false_source"] = GLib.timeout_add(600, no_status_expired)

    def cancel_line(line):
        if request is None or request["ignored"]:
            return
        match = re.fullmatch(r"cancel\s+(\d+)\s*", line)
        if not match or int(match.group(1)) != request["id"] or request["pid"] is None:
            return
        info = read_proc(request["pid"])
        if (info is None or info["start_time"] != request["start_time"]
                or info["real_uid"] != os.getuid()):
            return
        try:
            os.kill(request["pid"], signal.SIGTERM)
            request["cancel_requested"] = True
        except OSError as exc:
            print(f"fingerprint-watch: cancel: {exc}", file=sys.stderr, flush=True)

    def stdin_ready(_fd, condition):
        if condition & (GLib.IO_HUP | GLib.IO_ERR):
            loop.quit()
            return GLib.SOURCE_REMOVE
        try:
            chunk = os.read(0, 4096)
        except OSError:
            loop.quit()
            return GLib.SOURCE_REMOVE
        if not chunk:
            loop.quit()
            return GLib.SOURCE_REMOVE
        stdin_buffer.extend(chunk)
        while b"\n" in stdin_buffer:
            raw_line, _, tail = stdin_buffer.partition(b"\n")
            stdin_buffer[:] = tail
            cancel_line(raw_line.decode("ascii", "ignore"))
        return GLib.SOURCE_CONTINUE

    def stop(_signum, _frame):
        loop.quit()

    bus.signal_subscribe(FPRINT, None, None, None, None,
                         Gio.DBusSignalFlags.NONE, on_signal)
    bus.signal_subscribe(DBUS, DBUS_IFACE, "NameOwnerChanged", DBUS_PATH, None,
                         Gio.DBusSignalFlags.NONE, on_signal)
    try:
        GLib.io_add_watch(0, GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, stdin_ready)
        signal.signal(signal.SIGTERM, stop)
        signal.signal(signal.SIGINT, stop)
        loop.run()
    finally:
        clear_request()
    return 0


def main():
    try:
        return run_watcher()
    except Exception as exc:
        print(f"fingerprint-watch: {exc}", file=sys.stderr, flush=True)
        return 1


if __name__ == "__main__":
    sys.exit(main())
