#!/usr/bin/env python3
"""Offline protocol tests: python3 scripts/test_bluetooth_pair.py."""

import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("bluetooth_pair", Path(__file__).with_name("bluetooth-pair.py"))
pair = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pair)


class AgentDecisionTests(unittest.TestCase):
    target = "/org/bluez/hci0/dev_6C_AC_C2_F0_6D_C5"
    other = "/org/bluez/hci0/dev_11_22_33_44_55_66"

    def test_wrong_device_rejected_for_all_device_methods(self):
        for method, args in (
            ("RequestPinCode", (self.other,)),
            ("DisplayPinCode", (self.other, "1234")),
            ("RequestPasskey", (self.other,)),
            ("DisplayPasskey", (self.other, 42, 0)),
            ("RequestConfirmation", (self.other, 42)),
            ("RequestAuthorization", (self.other,)),
            ("AuthorizeService", (self.other, "uuid")),
        ):
            with self.subTest(method=method):
                self.assertEqual(pair.agent_decision(method, args, self.target), (False, None))

    def test_confirmation_and_display_passkey(self):
        self.assertEqual(pair.agent_decision("RequestConfirmation", (self.target, 42), self.target),
                         (True, {"event": "confirm", "passkey": "000042"}))
        self.assertEqual(pair.agent_decision("DisplayPasskey", (self.target, 42, 0), self.target),
                         (True, {"event": "passkey", "passkey": "000042"}))
        self.assertEqual(pair.agent_decision("DisplayPasskey", (self.target, 123456, 3), self.target), (True, None))

    def test_pin_authorization_and_service(self):
        self.assertEqual(pair.agent_decision("DisplayPinCode", (self.target, "1234"), self.target),
                         (True, {"event": "pin", "pin": "1234"}))
        self.assertEqual(pair.agent_decision("RequestAuthorization", (self.target,), self.target), (True, None))
        self.assertEqual(pair.agent_decision("AuthorizeService", (self.target, "uuid"), self.target), (True, None))

    def test_unsupported_input_and_lifecycle(self):
        self.assertEqual(pair.agent_decision("RequestPinCode", (self.target,), self.target), (False, None))
        self.assertEqual(pair.agent_decision("RequestPasskey", (self.target,), self.target), (False, None))
        for method in ("Release", "Cancel"):
            self.assertEqual(pair.agent_decision(method, (), self.target), (True, None))
        self.assertEqual(pair.agent_decision("Unknown", (), self.target), (False, None))


class DevicePathTests(unittest.TestCase):
    def test_valid_device_paths(self):
        self.assertTrue(pair.valid_device_path("/org/bluez/hci0/dev_6C_AC_C2_F0_6D_C5"))
        self.assertTrue(pair.valid_device_path("/org/bluez/hci12/dev_00_01_02_03_04_05"))
        for value in (None, 3, "", "/org/bluez/hci0/dev_6c_AC_C2_F0_6D_C5",
                      "/org/bluez/hci0/dev_6C_AC_C2_F0_6D", "/org/bluez/hci/dev_6C_AC_C2_F0_6D_C5",
                      "/org/bluez/hci0/dev_6C:AC:C2:F0:6D:C5"):
            with self.subTest(value=value):
                self.assertFalse(pair.valid_device_path(value))


if __name__ == "__main__":
    unittest.main()
