#!/usr/bin/env python3
"""Offline tests: python3 scripts/test_fingerprint_watch.py."""

import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("fingerprint_watch", Path(__file__).with_name("fingerprint-watch.py"))
watch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(watch)


class ProcessMetadataTests(unittest.TestCase):
    def test_tty_name(self):
        self.assertEqual(watch.tty_name(0), "")
        self.assertEqual(watch.tty_name((136 << 8) | 3), "pts/3")
        self.assertEqual(watch.tty_name((4 << 8) | 2), "tty2")
        self.assertEqual(watch.tty_name((5 << 8) | 1), "")

    def test_format_command(self):
        self.assertEqual(watch.format_command(b"sudo\0-k\0-S\0true\0"), "sudo -k -S true")
        self.assertEqual(watch.format_command(b"one\ttwo\0"), "one two")
        self.assertEqual(len(watch.format_command(b"x" * 110)), 96)
        self.assertTrue(watch.format_command(b"x" * 110).endswith("…"))

    def test_trust(self):
        self.assertTrue(watch.is_trusted("sudo", 1000, 1000))
        self.assertTrue(watch.is_trusted("pkexec", 0, 1000))
        self.assertTrue(watch.is_trusted("polkit-agent-he", 1000, 1000))
        self.assertFalse(watch.is_trusted("sudo", 1001, 1000))
        self.assertFalse(watch.is_trusted("bash", 1000, 1000))


class PamTests(unittest.TestCase):
    def test_pam_options_and_defaults(self):
        text = "# auth required pam_fprintd.so timeout=1\nauth sufficient pam_fprintd.so max-tries=4 timeout=7"
        self.assertEqual(watch.parse_pam_fprintd(text), (7000, 4))
        self.assertEqual(watch.parse_pam_fprintd("auth sufficient pam_fprintd.so max_tries=2"), (30000, 2))
        self.assertEqual(watch.parse_pam_fprintd("auth sufficient pam_unix.so"), (30000, 3))
        self.assertEqual(watch.parse_pam_fprintd("auth sufficient pam_fprintd.so timeout=no max-tries=no"),
                         (30000, 3))

    def test_service_mapping(self):
        for comm, expected in (("sudo", "sudo"), ("su", "su"), ("pkexec", "polkit-1"),
                               ("polkit-agent-he", "polkit-1"), ("bash", None)):
            with self.subTest(comm=comm):
                self.assertEqual(watch.pam_service_for(comm), expected)


class RequesterTests(unittest.TestCase):
    def candidate(self, name, pid, age=None, comm="bash", uid=1000, children=False):
        return {"name": name, "serial": watch.serial_of(name), "age": age, "pid": pid,
                "comm": comm, "real_uid": uid, "has_children": children}

    def test_serial_order_and_numeric_suffix(self):
        self.assertEqual(watch.serial_of(":1.123"), (1, 123))
        self.assertEqual(watch.serial_of(":2.7"), (2, 7))
        self.assertEqual(watch.serial_of("org.example"), (-1, -1))
        candidates = [self.candidate(":1.9", 9, 1), self.candidate(":1.10", 10, 1)]
        self.assertEqual(watch.select_requester(candidates, set(), 1000), (":1.10", 10))

    def test_step_one_newest_recent_connection_any_comm(self):
        candidates = [self.candidate(":1.8", 8, 2, "bash"),
                      self.candidate(":1.10", 10, 1, "cat")]
        self.assertEqual(watch.select_requester(candidates, set(), 1000), (":1.10", 10))

    def test_step_two_trusted_connection_without_children(self):
        candidates = [self.candidate(":1.8", 8, None, "sudo", 1000),
                      self.candidate(":1.10", 10, None, "pkexec", 0)]
        self.assertEqual(watch.select_requester(candidates, set(), 1000), (":1.10", 10))

    def test_step_two_passes_trusted_process_with_children(self):
        candidates = [self.candidate(":1.10", 10, None, "sudo", 1000, True),
                      self.candidate(":1.9", 9, None, "su", 1000, False)]
        self.assertEqual(watch.select_requester(candidates, set(), 1000), (":1.9", 9))

    def test_step_three_recent_fallback_then_step_four_unknown(self):
        candidates = [self.candidate(":1.8", 8, 8), self.candidate(":1.10", 10, 11)]
        self.assertEqual(watch.select_requester(candidates, set(), 1000), (":1.8", 8))
        self.assertIsNone(watch.select_requester(
            [self.candidate(":1.10", 10, None)], set(), 1000))

    def test_skip_set_applies_to_every_selection_step(self):
        candidates = [self.candidate(":1.10", 100, 1, "cat"),
                      self.candidate(":1.9", 200, 2, "sudo", 1000)]
        self.assertEqual(watch.select_requester(candidates, {100}, 1000), (":1.9", 200))
        self.assertIsNone(watch.select_requester(candidates, {100, 200}, 1000))

    def test_descendant_with_injected_parent_lookup(self):
        parents = {12: 11, 11: 10, 10: 1, 20: 0}
        parent_of = lambda pid: parents.get(pid, 0)
        self.assertTrue(watch.is_descendant(12, 10, parent_of))
        self.assertTrue(watch.is_descendant(10, 10, parent_of))
        self.assertFalse(watch.is_descendant(20, 10, parent_of))


class NoMatchTests(unittest.TestCase):
    def test_cancel_and_dead_requester_take_priority(self):
        self.assertEqual(watch.classify_no_match(False, False, 500, 5000, True, True), "cancelled")
        self.assertEqual(watch.classify_no_match(False, False, 500, 5000, False, False), "cancelled")

    def test_supported_finger_present_branches(self):
        self.assertEqual(watch.classify_no_match(True, True, 200, 5000, False, True), "mismatch")
        self.assertEqual(watch.classify_no_match(False, True, 4600, 5000, False, True), "timeout")
        self.assertEqual(watch.classify_no_match(False, True, 4599, 5000, False, True), "cancelled")

    def test_unsupported_finger_present_branches(self):
        self.assertEqual(watch.classify_no_match(False, False, 4600, 5000, False, True), "timeout")
        self.assertEqual(watch.classify_no_match(False, False, 4599, 5000, False, True), "mismatch")


if __name__ == "__main__":
    unittest.main()
