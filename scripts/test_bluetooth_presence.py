#!/usr/bin/env python3
"""Offline protocol tests: python3 scripts/test_bluetooth_presence.py."""

import importlib.util
import contextlib
import io
from pathlib import Path
import struct
import unittest
from unittest import mock

spec = importlib.util.spec_from_file_location("bluetooth_presence", Path(__file__).with_name("bluetooth-presence.py"))
presence = importlib.util.module_from_spec(spec)
spec.loader.exec_module(presence)


class DisconnectTests(unittest.TestCase):
    def test_should_handle_disconnect(self):
        for connected, wait_pending, expected in (
            (False, False, False),
            (False, True, True),
            (True, False, True),
            (True, True, True),
        ):
            with self.subTest(connected=connected, wait_pending=wait_pending):
                self.assertEqual(presence.should_handle_disconnect(connected, wait_pending), expected)

    def test_classify_disconnect_reasons(self):
        for reason in ("org.bluez.Reason.Local", "org.bluez.Reason.Remote", "org.bluez.Reason.Suspend"):
            self.assertEqual(presence.classify_disconnect(reason), "intentional")
        for reason in ("org.bluez.Reason.Timeout", "org.bluez.Reason.Unknown",
                       "org.bluez.Reason.Authentication", None, "", "unrecognised"):
            self.assertEqual(presence.classify_disconnect(reason), "lost")

    def test_resolve_disconnect_branches(self):
        self.assertEqual(presence.resolve_disconnect("org.bluez.Reason.Timeout", False, True),
                         ("disconnected", "removed"))
        self.assertEqual(presence.resolve_disconnect("org.bluez.Reason.Timeout", True, False),
                         ("disconnected", "adapter-off"))
        self.assertEqual(presence.resolve_disconnect("org.bluez.Reason.Timeout", True, True),
                         ("away", "org.bluez.Reason.Timeout"))
        self.assertEqual(presence.resolve_disconnect(None, True, True), ("away", "unknown"))
        self.assertEqual(presence.resolve_disconnect("org.bluez.Reason.Local", True, True),
                         ("disconnected", "org.bluez.Reason.Local"))

    def test_should_restart_scan_branches(self):
        for discovering, ble_enabled, powered, stopping, expected in (
            (False, True, True, False, True),
            (True, True, True, False, False),
            (None, True, True, False, False),
            (False, False, True, False, False),
            (False, True, False, False, False),
            (False, True, True, True, False),
            (0, True, True, False, False),
        ):
            with self.subTest(discovering=discovering, ble_enabled=ble_enabled,
                              powered=powered, stopping=stopping):
                self.assertIs(presence.should_restart_scan(
                    discovering, ble_enabled, powered, stopping), expected)


class DistanceGateTests(unittest.TestCase):
    def test_near_then_far_fires_once_and_rearms(self):
        gate = presence.DistanceGate(-70, far_samples=2, near_samples=2, hysteresis=2)
        self.assertFalse(gate.feed(-68))
        self.assertFalse(gate.feed(-68))
        self.assertTrue(gate.armed)
        self.assertFalse(gate.feed(-71))
        self.assertTrue(gate.feed(-71))
        self.assertTrue(gate.far)
        self.assertFalse(gate.feed(-72))
        self.assertFalse(gate.feed(-72))
        self.assertFalse(gate.feed(-68))
        self.assertFalse(gate.feed(-68))
        self.assertTrue(gate.armed)
        self.assertFalse(gate.feed(-71))
        self.assertTrue(gate.feed(-71))

    def test_starts_far_and_does_not_repeat(self):
        gate = presence.DistanceGate(-70, far_samples=2)
        self.assertFalse(gate.feed(-80))
        self.assertFalse(gate.feed(-80))
        self.assertTrue(gate.far)
        self.assertFalse(gate.armed)
        for _ in range(5):
            self.assertFalse(gate.feed(-80))

    def test_none_dead_band_and_threshold_disabled(self):
        gate = presence.DistanceGate(-70, far_samples=2, near_samples=2, hysteresis=2)
        self.assertFalse(gate.feed(-71))
        self.assertFalse(gate.feed(None))
        self.assertFalse(gate.feed(-71))
        self.assertTrue(gate.far)
        gate.reset()
        gate.feed(-71)
        gate.feed(-69)
        self.assertFalse(gate.feed(-71))
        self.assertFalse(gate.far)
        disabled = presence.DistanceGate(None)
        for _ in range(5):
            self.assertFalse(disabled.feed(-100))
        self.assertFalse(disabled.far)
        self.assertFalse(disabled.armed)


class BleGateTests(unittest.TestCase):
    def test_one_weak_sample_and_seven_second_gap_is_ignored(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        gate.sample(1, -67)
        self.assertIsNone(gate.tick(8))
        gate.sample(8, -49)
        self.assertTrue(gate.armed)
        self.assertIsNone(gate.tick(20))

    def test_two_weak_samples_then_strong_do_not_fire(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        gate.sample(1, -67)
        gate.sample(2, -70)
        gate.sample(3, -49)
        self.assertIsNone(gate.tick(20))
        self.assertTrue(gate.armed)

    def test_two_weak_samples_then_silence_fire_faded_once(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        gate.sample(1, -67)
        gate.sample(2, -70)
        self.assertIsNone(gate.tick(17.9))
        self.assertEqual(gate.tick(18), "ble-faded")
        self.assertIsNone(gate.tick(30))
        self.assertFalse(gate.armed)

    def test_three_weak_samples_over_six_seconds_fire_distance_once(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        gate.sample(1, -67)
        gate.sample(4, -70)
        gate.sample(7, -71)
        self.assertEqual(gate.tick(7), "ble-distance")
        self.assertIsNone(gate.tick(30))

    def test_three_weak_samples_within_three_seconds_wait_for_duration(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        gate.sample(1, -67)
        gate.sample(2, -70)
        gate.sample(3, -71)
        self.assertIsNone(gate.tick(3.9))
        self.assertEqual(gate.tick(7), "ble-distance")

    def test_silence_boundary_and_near_sample_rearms(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        self.assertIsNone(gate.tick(29))
        self.assertEqual(gate.tick(30), "ble-silent")
        self.assertIsNone(gate.tick(40))
        gate.sample(41, -49)
        self.assertTrue(gate.armed)
        self.assertEqual(gate.tick(71), "ble-silent")

    def test_recorded_walk_out_trace_fires_by_nine_seconds(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        gate.sample(2, -78)
        gate.sample(4, -95)
        gate.sample(7, -96)
        self.assertEqual(gate.tick(8), "ble-distance")

    def test_current_median_history_detail_and_reset(self):
        gate = presence.BleGate(-60)
        gate.sample(0, -49)
        gate.sample(1, -50)
        gate.sample(2, -67)
        self.assertEqual(gate.current(2), -50)
        self.assertEqual(gate.current(7), -67)
        self.assertIsNone(gate.current(8))
        self.assertEqual(gate.detail(8), {
            "since_heard": 6.0, "below_count": 1, "heard_30s": 3, "threshold": -60})
        self.assertEqual(gate.detail(40), {
            "since_heard": 38, "below_count": 1, "heard_30s": 0, "threshold": -60})
        gate.reset()
        self.assertFalse(gate.armed)
        self.assertFalse(gate.far)
        self.assertEqual(gate.detail(40), {
            "since_heard": None, "below_count": 0, "heard_30s": 0, "threshold": -60})


class RelevantObjectChangeTests(unittest.TestCase):
    def test_relevant_changes(self):
        mac = "AA:BB:CC:DD:EE:FF"
        matching = ("/org/bluez/hci0/dev_AA", {"org.bluez.Device1": {"Address": "aa:bb:cc:dd:ee:ff"}})
        self.assertTrue(presence.relevant_object_change("InterfacesAdded", matching, mac, "/old"))
        self.assertFalse(presence.relevant_object_change("InterfacesAdded", (matching[0], {
            "org.bluez.Device1": {"Address": "00:00:00:00:00:00"}}), mac, None))
        self.assertFalse(presence.relevant_object_change("InterfacesAdded", (matching[0], {
            "org.bluez.Adapter1": {"Address": mac}}), mac, None))
        self.assertTrue(presence.relevant_object_change("InterfacesRemoved", ("/device", ["org.bluez.Device1"]), mac, "/device"))
        self.assertFalse(presence.relevant_object_change("InterfacesRemoved", ("/other", ["org.bluez.Device1"]), mac, "/device"))

    def test_zero_rssi_threshold_arms_and_fires(self):
        gate = presence.DistanceGate(0)
        self.assertFalse(gate.feed(0))
        self.assertFalse(gate.feed(0))
        self.assertTrue(gate.armed)
        self.assertFalse(gate.far)
        self.assertFalse(gate.feed(-1))
        self.assertFalse(gate.feed(-1))
        self.assertTrue(gate.feed(-1))
        self.assertFalse(gate.feed(-1))
        self.assertFalse(gate.feed(0))
        self.assertFalse(gate.feed(0))
        self.assertTrue(gate.armed)


class HciTests(unittest.TestCase):
    def test_parse_connection_list_acl_and_sco(self):
        header = struct.pack("<HH", 0, 2)
        acl = struct.pack("<H6sBBHI", 0x000B, bytes.fromhex("665544332211"), 0x01, 0, 0, 0)
        sco = struct.pack("<H6sBBHI", 0x000C, bytes.fromhex("FFEEDDCCBBAA"), 0x00, 0, 0, 0)
        self.assertEqual(presence.parse_conn_list(header + acl + sco), [
            (0x000B, "11:22:33:44:55:66", "bredr"),
            (0x000C, "AA:BB:CC:DD:EE:FF", None)])

    def test_build_rssi_command(self):
        self.assertEqual(presence.build_read_rssi(0x000B), bytes.fromhex("010514020b00"))

    def test_parse_rssi_reply(self):
        self.assertIsNone(presence.parse_rssi_reply(bytes.fromhex("040e0701051402ff0e80"), 0x0EFF))
        success = bytes.fromhex("040e07010514000b00f6")
        self.assertEqual(presence.parse_rssi_reply(success, 0x000B), -10)
        self.assertIsNone(presence.parse_rssi_reply(success, 0x000C))
        self.assertIsNone(presence.parse_rssi_reply(success[:-1], 0x000B))


class CliTests(unittest.TestCase):
    def test_mac_validation(self):
        self.assertTrue(presence.valid_mac("AA:BB:CC:DD:EE:FF"))
        self.assertTrue(presence.valid_mac("aa:bb:cc:dd:ee:ff"))
        for value in ("not-a-mac", "AA:BB:CC:DD:EE", "GG:BB:CC:DD:EE:FF", "AA-BB-CC-DD-EE-FF"):
            self.assertFalse(presence.valid_mac(value))

    def test_ble_option_validation(self):
        for option, value in (("--ble-far-samples", "0"), ("--ble-weak-silence", "0")):
            with self.subTest(option=option), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as raised:
                    presence.main(["AA:BB:CC:DD:EE:FF", option, value])
                self.assertEqual(raised.exception.code, 2)

    def test_ble_options_are_wired_through_monitor(self):
        with mock.patch.object(presence, "run_monitor", return_value=0) as run_monitor:
            result = presence.main(["AA:BB:CC:DD:EE:FF", "--ble-far-samples", "4",
                                    "--ble-weak-silence", "18"])
        self.assertEqual(result, 0)
        self.assertEqual(run_monitor.call_args.args[-2:], (4, 18.0))


if __name__ == "__main__":
    unittest.main()
