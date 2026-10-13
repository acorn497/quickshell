#!/usr/bin/env python3
"""Read-only BlueZ presence monitor for one paired device."""

import argparse
import fcntl
import json
import statistics
import os
import re
import signal
import socket
import struct
import sys


INTENTIONAL_REASONS = {
    "org.bluez.Reason.Local",
    "org.bluez.Reason.Remote",
    "org.bluez.Reason.Suspend",
}
MAC_PATTERN = re.compile(r"\A(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\Z")
HCIGETCONNLIST = 0x800448D4


def valid_mac(mac):
    return isinstance(mac, str) and MAC_PATTERN.fullmatch(mac) is not None


def classify_disconnect(reason):
    return "intentional" if reason in INTENTIONAL_REASONS else "lost"


def resolve_disconnect(reason, device_present, adapter_powered):
    if not device_present:
        return "disconnected", "removed"
    if not adapter_powered:
        return "disconnected", "adapter-off"
    if classify_disconnect(reason) == "lost":
        return "away", reason or "unknown"
    return "disconnected", reason


def should_handle_disconnect(connected, wait_pending):
    return connected or wait_pending


def should_restart_scan(discovering, ble_enabled, powered, stopping):
    return discovering is False and ble_enabled and powered and not stopping


# BlueZ delivers advertisements in roughly 10-second windows with 3–6.6-second blind gaps, one gap about every 15 seconds.
# Detection limits must exceed a missed scan cycle, which can stretch silence to 15–20 seconds or about 30 seconds for two misses.
class BleGate:
    def __init__(self, threshold, far_seconds=6.0, silence_seconds=30.0, min_far_samples=3,
                 weak_silence_seconds=16.0):
        self.threshold = threshold
        self.far_seconds = far_seconds
        self.silence_seconds = silence_seconds
        self.min_far_samples = min_far_samples
        self.weak_silence_seconds = weak_silence_seconds
        self.reset()

    def reset(self):
        self.armed = False
        self.far = False
        self.last_heard = None
        self.last_rssi = None
        self.below_since = None
        self.below_count = 0
        self.samples = []

    def sample(self, now, rssi):
        self.last_heard = now
        self.last_rssi = rssi
        self.samples.append((now, rssi))
        self._prune_samples(now)
        if rssi >= self.threshold:
            self.armed = True
            self.far = False
            self.below_since = None
            self.below_count = 0
        else:
            self.below_count += 1
            if self.below_since is None:
                self.below_since = now

    def tick(self, now):
        if not self.armed:
            return None
        cause = None
        if (self.below_since is not None and self.below_count >= self.min_far_samples
                and now - self.below_since >= self.far_seconds):
            cause = "ble-distance"
        elif (self.below_since is not None and self.below_count >= 2 and self.last_heard is not None
              and now - self.last_heard >= self.weak_silence_seconds):
            cause = "ble-faded"
        elif self.last_heard is not None and now - self.last_heard >= self.silence_seconds:
            cause = "ble-silent"
        if cause is not None:
            self.armed = False
            self.far = True
            self.below_since = None
            self.below_count = 0
        return cause

    def _prune_samples(self, now):
        self.samples = [(sample_time, rssi) for sample_time, rssi in self.samples
                        if now - sample_time <= 30.0]

    def detail(self, now):
        self._prune_samples(now)
        since_heard = None if self.last_heard is None else round(float(now - self.last_heard), 1)
        return {"since_heard": since_heard, "below_count": self.below_count,
                "heard_30s": len(self.samples), "threshold": self.threshold}

    def current(self, now, window=5.0):
        self._prune_samples(now)
        current_samples = [(sample_time, rssi) for sample_time, rssi in self.samples
                           if now - sample_time <= window]
        if not current_samples:
            return None
        return int(round(statistics.median(rssi for _, rssi in current_samples)))


def relevant_object_change(member, args, mac, device_path):
    if member == "InterfacesAdded" and len(args) >= 2:
        path, interfaces = args[:2]
        raw = interfaces.get("org.bluez.Device1", {})
        return str(raw.get("Address", "")).upper() == mac.upper()
    if member == "InterfacesRemoved" and len(args) >= 2:
        return args[0] == device_path
    return False


class DistanceGate:
    def __init__(self, threshold, far_samples=3, near_samples=2, hysteresis=0):
        self.threshold = threshold
        self.far_samples = far_samples
        self.near_samples = near_samples
        self.hysteresis = hysteresis
        self.reset()

    def reset(self):
        self.far = False
        self.armed = False
        self.far_streak = 0
        self.near_streak = 0

    def feed(self, rssi):
        if self.threshold is None or rssi is None:
            return False
        if rssi < self.threshold:
            self.far_streak += 1
            self.near_streak = 0
            if self.far_streak >= self.far_samples and not self.far:
                self.far = True
                if self.armed:
                    self.armed = False
                    return True
        elif rssi >= self.threshold + self.hysteresis:
            self.near_streak += 1
            self.far_streak = 0
            if self.near_streak >= self.near_samples:
                self.far = False
                self.armed = True
        else:
            self.far_streak = 0
            self.near_streak = 0
        return False


def parse_conn_list(buf):
    if len(buf) < 4:
        return []
    _, count = struct.unpack_from("<HH", buf)
    entries = []
    for index in range(count):
        offset = 4 + index * 16
        if len(buf) < offset + 16:
            break
        handle, address, kind, _out, _state, _mode = struct.unpack_from("<H6sBBHI", buf, offset)
        mac = ":".join(f"{byte:02X}" for byte in reversed(address))
        link = "bredr" if kind == 0x01 else "le" if kind == 0x80 else None
        entries.append((handle, mac, link))
    return entries


def build_read_rssi(handle):
    return struct.pack("<BHBH", 0x01, 0x1405, 2, handle)


def parse_rssi_reply(data, handle):
    if len(data) < 10 or data[0] != 0x04 or data[1] != 0x0E:
        return None
    length = data[2]
    if len(data) < 3 + length or length < 7:
        return None
    _ncmd, opcode, status, reply_handle, rssi = struct.unpack_from("<BHBHb", data, 3)
    if opcode != 0x1405 or status != 0 or reply_handle != handle:
        return None
    return rssi


class RssiReader:
    def __init__(self, dev_id):
        self.dev_id = dev_id
        self.sock = None

    def _open(self):
        sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, socket.BTPROTO_HCI)
        try:
            sock.bind((self.dev_id,))
            sock.settimeout(1.0)
            sock.setsockopt(0, 2, struct.pack("<IIIH2x", 1 << 4, 1 << 0x0E, 0, 0x1405))
        except OSError:
            sock.close()
            raise
        self.sock = sock

    def close(self):
        if self.sock is not None:
            self.sock.close()
            self.sock = None

    def read(self, mac):
        try:
            if self.sock is None:
                self._open()
            buf = bytearray(struct.pack("<HH", self.dev_id, 16) + bytes(16 * 16))
            fcntl.ioctl(self.sock.fileno(), HCIGETCONNLIST, buf)
            matches = [entry for entry in parse_conn_list(buf) if entry[1] == mac.upper() and entry[2] is not None]
            if not matches:
                return None
            handle, _address, link = matches[0]
            self.sock.send(build_read_rssi(handle))
            rssi = parse_rssi_reply(self.sock.recv(64), handle)
            return (rssi, link) if rssi is not None else None
        except OSError:
            self.close()
            return None


def emit(value):
    try:
        print(json.dumps(value, separators=(",", ":")), flush=True)
    except BrokenPipeError:
        # Exit cleanly because the parent shell has already closed the pipe.
        os._exit(0)


def run_monitor(mac, threshold=None, interval=2.0, far_samples=3, near_samples=2, hysteresis=0,
                ble_threshold=None, ble_far_seconds=6.0, ble_silence=30.0, ble_far_samples=3,
                ble_weak_silence=16.0):
    # Importing this module for protocol tests must not initialize D-Bus.
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib

    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
    bluez = "org.bluez"
    manager = "org.freedesktop.DBus.ObjectManager"
    props_iface = "org.freedesktop.DBus.Properties"
    device_iface = "org.bluez.Device1"
    adapter_iface = "org.bluez.Adapter1"
    loop = GLib.MainLoop()
    helper_started = GLib.get_monotonic_time() / 1e6
    gate = DistanceGate(threshold, far_samples, near_samples, hysteresis)
    ble_gate = (BleGate(ble_threshold, ble_far_seconds, ble_silence, ble_far_samples, ble_weak_silence)
                if ble_threshold is not None else None)
    reader = None
    state = {"present": False, "connected": False, "rssi": None, "link": None, "far": False, "armed": False,
             "ble_rssi": None, "ble_armed": False}
    emitted = None
    device_path = None
    adapter_path = None
    powered = True
    discovering = None
    disconnect_wait = None
    poll_source = None
    ble_tick_source = None
    discovery_source = None
    restart_source = None
    stopping = False
    path_subscriptions = {}

    def subscribe_paths():
        nonlocal path_subscriptions
        wanted = {path for path in (device_path, adapter_path) if path}
        for path in set(path_subscriptions) - wanted:
            for subscription_id in path_subscriptions.pop(path):
                bus.signal_unsubscribe(subscription_id)
        for path in wanted - set(path_subscriptions):
            ids = [bus.signal_subscribe(bluez, props_iface, "PropertiesChanged", path, None,
                                        Gio.DBusSignalFlags.NONE, on_signal)]
            if path == device_path:
                ids.append(bus.signal_subscribe(bluez, device_iface, "Disconnected", path, None,
                                                Gio.DBusSignalFlags.NONE, on_signal))
            path_subscriptions[path] = ids

    def discovery_done(connection, result, _data=None):
        try:
            connection.call_finish(result)
        except Exception as exc:
            remote = Gio.DBusError.get_remote_error(exc) if hasattr(Gio, "DBusError") else None
            if remote != "org.bluez.Error.InProgress":
                print(f"bluetooth-presence: BLE discovery: {exc}", file=sys.stderr, flush=True)

    def reassert_discovery():
        if ble_gate is None or not adapter_path or not powered:
            return
        bus.call(bluez, adapter_path, adapter_iface, "SetDiscoveryFilter",
                 GLib.Variant("(a{sv})", ({"Transport": GLib.Variant("s", "le"),
                                           "DuplicateData": GLib.Variant("b", True),
                                           "Pattern": GLib.Variant("s", mac.upper())},)),
                 None, Gio.DBusCallFlags.NONE, -1, None, discovery_done, None)
        bus.call(bluez, adapter_path, adapter_iface, "StartDiscovery", None, None,
                 Gio.DBusCallFlags.NONE, -1, None, discovery_done, None)

    def restart_scan(retry=False):
        nonlocal restart_source
        restart_source = None
        if not should_restart_scan(discovering, ble_gate is not None, powered, stopping):
            return GLib.SOURCE_REMOVE
        print("bluetooth-presence: scan stopped by another client; restarting",
              file=sys.stderr, flush=True)
        reassert_discovery()
        if not retry:
            restart_source = GLib.timeout_add(5000, lambda: restart_scan(True))
        return GLib.SOURCE_REMOVE

    def schedule_restart_scan():
        nonlocal restart_source
        if restart_source is None:
            restart_source = GLib.timeout_add(300, restart_scan)

    def ble_tick():
        if ble_gate is None:
            return GLib.SOURCE_CONTINUE
        now = GLib.get_monotonic_time() / 1e6
        cause = ble_gate.tick(now)
        if cause:
            away = {"event": "away", "cause": cause,
                    "detail": {**ble_gate.detail(now), "discovering": discovering,
                               "uptime": int(now - helper_started)}}
            if cause in ("ble-distance", "ble-faded"):
                away["rssi"] = ble_gate.current(now)
                if away["rssi"] is None and ble_gate.last_heard is not None:
                    away["rssi"] = ble_gate.last_rssi
            emit(away)
        state["ble_rssi"] = ble_gate.current(now)
        state["ble_armed"] = ble_gate.armed
        state_line()
        return GLib.SOURCE_CONTINUE

    def state_line(force=False):
        nonlocal emitted
        snapshot = dict(state)
        if force or snapshot != emitted:
            emit({"event": "state", **snapshot})
            emitted = snapshot

    def lookup_objects():
        result = bus.call_sync(bluez, "/", manager, "GetManagedObjects", None,
                               GLib.VariantType.new("(a{oa{sa{sv}}})"), Gio.DBusCallFlags.NONE, -1, None)
        return result.unpack()[0]

    def current_object():
        objects = lookup_objects()
        for path, interfaces in objects.items():
            raw = interfaces.get(device_iface)
            if raw and str(raw.get("Address", "")).upper() == mac.upper():
                return path, raw, objects
        return None, {}, objects

    def adapter_info(objects):
        raw = objects.get(adapter_path, {}).get(adapter_iface, {}) if adapter_path else {}
        return bool(raw.get("Powered", False))

    def clear_reader():
        nonlocal reader
        if reader is not None:
            reader.close()
            reader = None

    def stop_polling():
        nonlocal poll_source
        if poll_source is not None:
            GLib.source_remove(poll_source)
            poll_source = None

    def mark_connected():
        nonlocal reader, poll_source
        state["connected"] = True
        gate.reset()
        state.update(rssi=None, link=None, far=gate.far, armed=gate.armed)
        clear_reader()
        if adapter_path:
            try:
                reader = RssiReader(int(adapter_path.rsplit("hci", 1)[1]))
            except (ValueError, IndexError):
                reader = None
        if poll_source is None:
            poll_source = GLib.timeout_add(max(1, int(interval * 1000)), poll_rssi)
        state_line()

    def finish_disconnect(reason):
        nonlocal disconnect_wait
        if disconnect_wait is not None:
            GLib.source_remove(disconnect_wait)
            disconnect_wait = None
        stop_polling()
        kind, detail = resolve_disconnect(reason, state["present"], powered)
        gate.reset()
        state.update(connected=False, rssi=None, link=None, far=gate.far, armed=gate.armed)
        clear_reader()
        if kind == "away":
            emit({"event": "away", "cause": "link-lost", "reason": detail})
        else:
            emit({"event": "disconnected", "reason": detail})
        state_line()

    def decide_timeout():
        nonlocal disconnect_wait
        disconnect_wait = None
        finish_disconnect(None)
        return GLib.SOURCE_REMOVE

    def on_signal(_connection, _sender, path, _iface, member, parameters):
        nonlocal device_path, adapter_path, powered, discovering, disconnect_wait
        if member == "Disconnected" and path == device_path:
            if not should_handle_disconnect(state["connected"], disconnect_wait is not None):
                return
            reason, _message = parameters.unpack()
            finish_disconnect(reason)
            return
        if member == "PropertiesChanged":
            interface, changed, _invalidated = parameters.unpack()
            # Variant.unpack() recursively returns ordinary Python values.
            if path == device_path and interface == device_iface and "Connected" in changed:
                now = bool(changed["Connected"])
                if now and not state["connected"]:
                    mark_connected()
                elif not now and state["connected"] and disconnect_wait is None:
                    disconnect_wait = GLib.timeout_add(1000, decide_timeout)
            if path == adapter_path and interface == adapter_iface and "Powered" in changed:
                powered = bool(changed["Powered"])
                if not powered and state["connected"]:
                    finish_disconnect(None)
                elif powered:
                    reassert_discovery()
            if path == adapter_path and interface == adapter_iface and "Discovering" in changed:
                discovering = bool(changed["Discovering"])
                # bluetoothd stops discovery for all clients when another client that had set a discovery filter disconnects (measured, BlueZ 5.87), so this session must be re-requested as soon as Discovering drops.
                if should_restart_scan(discovering, ble_gate is not None, powered, stopping):
                    schedule_restart_scan()
            if ble_gate is not None and path == device_path and interface == device_iface and "RSSI" in changed:
                ble_gate.sample(GLib.get_monotonic_time() / 1e6, changed["RSSI"])
        elif member in ("InterfacesAdded", "InterfacesRemoved"):
            unpacked = parameters.unpack()
            if relevant_object_change(member, unpacked, mac, device_path):
                refresh_presence()

    def poll_rssi():
        nonlocal poll_source
        if not state["connected"]:
            poll_source = None
            return GLib.SOURCE_REMOVE
        sample = reader.read(mac) if reader is not None else None
        rssi, link = sample if sample is not None else (None, None)
        state["rssi"], state["link"] = rssi, link
        fired = gate.feed(rssi)
        state["far"], state["armed"] = gate.far, gate.armed
        if fired:
            emit({"event": "away", "cause": "distance", "rssi": rssi})
        state_line()
        return GLib.SOURCE_CONTINUE

    def refresh_presence():
        nonlocal device_path, adapter_path, powered, discovering, disconnect_wait
        old_device_path, old_adapter_path = device_path, adapter_path
        device_path, values, objects = current_object()
        adapter_path = values.get("Adapter") if device_path else None
        adapter_raw = objects.get(adapter_path, {}).get(adapter_iface, {}) if adapter_path else {}
        discovering = bool(adapter_raw["Discovering"]) if "Discovering" in adapter_raw else None
        if (old_device_path, old_adapter_path) != (device_path, adapter_path):
            subscribe_paths()
            if adapter_path:
                powered = adapter_info(objects)
                reassert_discovery()
        state["present"] = device_path is not None
        if device_path:
            powered = adapter_info(objects)
            connected = bool(values.get("Connected", False))
            if connected and not state["connected"]:
                mark_connected()
            elif not connected and state["connected"]:
                if disconnect_wait is None:
                    disconnect_wait = GLib.timeout_add(1000, decide_timeout)
        elif state["connected"]:
            finish_disconnect(None)
        else:
            stop_polling()
        state_line()

    def stop(_signum, _frame):
        loop.quit()

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    for signal_name in ("InterfacesAdded", "InterfacesRemoved"):
        bus.signal_subscribe(bluez, manager, signal_name, "/", None, Gio.DBusSignalFlags.NONE, on_signal)
    if ble_gate is not None:
        discovery_source = GLib.timeout_add_seconds(30, lambda: (reassert_discovery(), GLib.SOURCE_CONTINUE)[1])
        ble_tick_source = GLib.timeout_add_seconds(1, ble_tick)
    refresh_presence()
    try:
        loop.run()
    finally:
        stopping = True
        if restart_source is not None:
            GLib.source_remove(restart_source)
            restart_source = None
        if discovery_source is not None:
            GLib.source_remove(discovery_source)
        if ble_tick_source is not None:
            GLib.source_remove(ble_tick_source)
        if ble_gate is not None and adapter_path:
            try:
                bus.call_sync(bluez, adapter_path, adapter_iface, "StopDiscovery", None, None,
                              Gio.DBusCallFlags.NONE, -1, None)
            except Exception:
                pass
        for ids in path_subscriptions.values():
            for subscription_id in ids:
                bus.signal_unsubscribe(subscription_id)
        clear_reader()
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument("mac")
    parser.add_argument("--rssi-threshold", type=int)
    parser.add_argument("--interval", type=float, default=2.0)
    parser.add_argument("--far-samples", type=int, default=3)
    parser.add_argument("--near-samples", type=int, default=2)
    parser.add_argument("--hysteresis", type=int, default=0)
    parser.add_argument("--ble-threshold", type=int)
    parser.add_argument("--ble-far-seconds", type=float, default=6.0)
    parser.add_argument("--ble-silence", type=float, default=30.0)
    parser.add_argument("--ble-far-samples", type=int, default=3)
    parser.add_argument("--ble-weak-silence", type=float, default=16.0)
    args = parser.parse_args(argv)
    if not valid_mac(args.mac):
        parser.error("MAC must be AA:BB:CC:DD:EE:FF")
    if args.interval <= 0 or args.far_samples < 1 or args.near_samples < 1 or args.hysteresis < 0:
        parser.error("interval and sample counts must be positive; hysteresis must be non-negative")
    if args.ble_far_seconds <= 0 or args.ble_silence <= 0:
        parser.error("BLE durations must be positive")
    if args.ble_far_samples < 1:
        parser.error("--ble-far-samples must be at least 1")
    if args.ble_weak_silence <= 0:
        parser.error("--ble-weak-silence must be positive")
    try:
        return run_monitor(args.mac.upper(), args.rssi_threshold, args.interval,
                            args.far_samples, args.near_samples, args.hysteresis,
                            args.ble_threshold, args.ble_far_seconds, args.ble_silence,
                            args.ble_far_samples, args.ble_weak_silence)
    except Exception as exc:
        print(f"bluetooth-presence: {exc}", file=sys.stderr, flush=True)
        return 1


if __name__ == "__main__":
    sys.exit(main())
