#!/usr/bin/env python3
"""Offline protocol tests: python3 scripts/test_galaxy_buds_battery.py."""

import binascii
import importlib.util
import io
from pathlib import Path
import struct
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("buds_battery", Path(__file__).with_name("galaxy-buds-battery.py"))
buds = importlib.util.module_from_spec(spec)
spec.loader.exec_module(buds)


def frame(message_id, payload, flags=0x1000):
    """Synthetic capture: SOM, LE header, ID/payload, LE CRC, EOM."""
    body = bytes([message_id]) + bytes(payload)
    return (b"\xfd" + struct.pack("<H", len(body) + 2 | flags) + body
            + struct.pack("<H", binascii.crc_hqx(body, 0)) + b"\xdd")


def extended_payload():
    # Buds3 Pro revision 1. Independent layout from ExtendedStatusUpdateDecoder:
    # revision 0, ear type 1, L/R 2/3, placement 6, case 7, charging 42.
    payload = bytearray(72)
    payload[0:8] = bytes([1, 0, 88, 91, 1, 0, 0x22, 64])
    payload[42] = 0x11  # Left + case charging; right is not charging.
    payload[43] = 0x04  # Different value to catch accidentally using FE offset.
    return payload


def sequence(content):
    return b"\x35" + bytes([len(content)]) + content


def sdp_attributes(channel=7):
    # List of records -> attribute 0x0004 -> L2CAP and RFCOMM descriptors.
    l2cap = sequence(b"\x19\x01\x00")
    rfcomm = sequence(b"\x19\x00\x03\x08" + bytes([channel]))
    record = sequence(b"\x09\x00\x04" + sequence(l2cap + rfcomm))
    return sequence(record)


class BatteryProtocolTests(unittest.TestCase):
    def test_encode_noise_control_reference_frames_and_round_trip(self):
        references = ("fd 04 00 78 00 f0 81 dd", "fd 04 00 78 01 d1 91 dd",
                      "fd 04 00 78 02 b2 a1 dd", "fd 04 00 78 03 93 b1 dd")
        for mode, expected in enumerate(references):
            encoded = buds.encode_frame(0x78, bytes([mode]))
            self.assertEqual(encoded, bytes.fromhex(expected))
            self.assertEqual(buds.FrameParser().feed(encoded), [(0x78, bytes([mode]))])

    def test_noise_control_decoding(self):
        payload = bytearray(13)
        payload[12] = 3
        self.assertEqual(buds.decode_noise_control(0x61, payload), 3)
        self.assertEqual(buds.decode_noise_control(0x77, b"\x02\x01"), 2)
        self.assertEqual(buds.decode_noise_control(0x42, b"\x78\x01"), 1)
        self.assertIsNone(buds.decode_noise_control(0x42, b"\x60\x01"))
        self.assertIsNone(buds.decode_noise_control(0x77, b"\x04"))
        self.assertIsNone(buds.decode_noise_control(0x61, b"\x00" * 12))
        self.assertIsNone(buds.decode_noise_control(0x42, b"\x78"))

    def test_captured_acknowledgement_with_cycling_header_bits(self):
        captured = bytes.fromhex("fd 05 d0 42 78 01 1c e2 dd")
        messages = buds.FrameParser().feed(captured)
        self.assertEqual(messages, [(0x42, b"\x78\x01")])
        self.assertEqual(buds.decode_noise_control(*messages[0]), 1)

    def test_cycling_header_bits_and_type_flag_are_accepted(self):
        for cycling_bits in (0x0000, 0x4000, 0x8000, 0xc000):
            with self.subTest(cycling_bits=cycling_bits):
                self.assertEqual(
                    buds.FrameParser().feed(frame(0x42, b"\x78\x01", cycling_bits | 0x1000)),
                    [(0x42, b"\x78\x01")])

    def test_stdin_command_parsing(self):
        pending = bytearray()
        self.assertEqual(buds.consume_stdin(pending, b"noise 2\nnoise x\nnoise 4\n"), [2, None, None])
        self.assertEqual(buds.consume_stdin(pending, b"noi"), [])
        self.assertEqual(buds.consume_stdin(pending, b"se 1\n"), [1])

    def test_documented_crc_capture(self):
        # Known independent example from upstream Utils/Crc16.cs, lines 35-55.
        body = bytes.fromhex("61 02 00 4b 5f 01 00 00 00 01 05 00 02 00 13")
        self.assertEqual(binascii.crc_hqx(body, 0), 0xf30f)
        captured = bytes.fromhex("fd 11 10") + body + bytes.fromhex("0f f3 dd")
        self.assertEqual(buds.FrameParser().feed(captured), [(0x61, body[1:])])

    def test_buds3_pro_extended_status(self):
        messages = buds.FrameParser().feed(frame(0x61, extended_payload()))
        self.assertEqual(len(messages), 1)
        self.assertEqual(buds.decode_batteries(*messages[0]), {
            "left": 88, "right": 91, "case": 64,
            "leftCharging": True, "rightCharging": False, "caseCharging": True})

    def test_short_status_and_all_charging_bits(self):
        for bits in range(8):
            charging = (0x10 if bits & 4 else 0) | (0x04 if bits & 2 else 0) | (bits & 1)
            payload = bytes([1, 100, 0, 1, 0, 0x22, 50, charging])
            status = buds.decode_batteries(*buds.FrameParser().feed(frame(0x60, payload))[0])
            self.assertEqual((status["left"], status["right"], status["case"]), (100, 0, 50))
            self.assertEqual([status[key + "Charging"] for key in ("left", "right", "case")],
                             [bool(bits & 4), bool(bits & 2), bool(bits & 1)])

    def test_unknown_and_disconnected_levels(self):
        status = buds.decode_batteries(0x60, bytes([1, 255, 88, 1, 0, 0x20, 0]))
        self.assertEqual(status, {"left": None, "right": None, "case": None,
                                  "leftCharging": None, "rightCharging": None, "caseCharging": None})

    def test_missing_charging_is_unknown(self):
        status = buds.decode_batteries(0x61, extended_payload()[:8])
        self.assertEqual([status[key + "Charging"] for key in ("left", "right", "case")], [None] * 3)
        self.assertIsNone(buds.decode_batteries(0x60, b"\x00" * 6))
        self.assertIsNone(buds.decode_batteries(0x62, extended_payload()))

    def test_model_specific_extended_offsets(self):
        for model in (buds.BUDS_FE, buds.BUDS2_PRO):
            payload = extended_payload()
            payload[0] = 11
            status = buds.decode_batteries(0x61, payload, model)
            self.assertEqual([status[key + "Charging"] for key in ("left", "right", "case")], [False, True, False])
        status = buds.decode_batteries(0x61, extended_payload(), buds.BUDS2_PRO)
        self.assertIsNone(status["leftCharging"])

    def test_every_possible_chunk_boundary(self):
        capture = frame(0x61, extended_payload())
        expected = [(0x61, bytes(extended_payload()))]
        for boundary in range(len(capture) + 1):
            parser = buds.FrameParser()
            self.assertEqual(parser.feed(capture[:boundary]) + parser.feed(capture[boundary:]), expected)
        parser = buds.FrameParser()
        actual = []
        for byte in capture:
            actual += parser.feed(bytes([byte]))
        self.assertEqual(actual, expected)

    def test_resynchronization_and_coalesced_frames(self):
        good = frame(0x60, bytes([1, 80, 90, 1, 0, 0x22, 60, 0]))
        bad_crc = bytearray(good)
        bad_crc[5] ^= 1
        bad_eom = good[:-1] + b"\x00"
        capture = b"noise\xfd\x00\x00" + bad_crc + bad_eom + good + good
        self.assertEqual(buds.FrameParser().feed(capture), [(0x60, good[4:-3])] * 2)

    def test_length_high_bits_and_embedded_markers(self):
        payload = bytearray(300)
        payload[5:8] = bytes([0xfd, 0xdd, 0xfd])
        parser = buds.FrameParser()
        capture = frame(0x61, payload)
        self.assertEqual(parser.feed(capture), [(0x61, bytes(payload))])
        self.assertEqual(parser.feed(frame(0x61, payload, 0x2000)), [])


class SdpTests(unittest.TestCase):
    def test_samsung_protocol_descriptor_channel(self):
        self.assertEqual(buds.channel_from_attributes(sdp_attributes()), 7)

    def test_invalid_sdp_and_channels(self):
        for data in (b"", sdp_attributes()[:-1], sdp_attributes(0), sdp_attributes(31), sequence(b"")):
            with self.assertRaises(buds.MonitorError):
                buds.channel_from_attributes(data)

    def test_sdp_continuation_and_exact_uuid_query(self):
        attributes = sdp_attributes(12)
        chunks = [attributes[:8], attributes[8:]]

        def response(transaction, content, continuation):
            params = struct.pack(">H", len(content)) + content + continuation
            return struct.pack(">BHH", 7, transaction, len(params)) + params

        with patch.object(buds.socket, "socket") as make_socket:
            sock = make_socket.return_value.__enter__.return_value
            sock.recv.side_effect = [response(1, chunks[0], b"\x01\xab"), response(2, chunks[1], b"\x00")]
            self.assertEqual(buds.find_channel("D0:56:FB:72:03:6E"), 12)
            sock.connect.assert_called_once_with(("D0:56:FB:72:03:6E", 1))
            query = sock.sendall.call_args_list[0].args[0]
            self.assertEqual(query[5:24], b"\x35\x11\x1c" + buds.uuid.UUID(buds.SAMSUNG_SPP).bytes)
            self.assertEqual(sock.sendall.call_args_list[1].args[0][-2:], b"\x01\xab")


class DeviceTests(unittest.TestCase):
    def test_buds3_pro_model_and_renamed_alias(self):
        self.assertEqual(buds.select_model({"Name": "Galaxy Buds3 Pro", "Alias": "My earbuds"}), 10)
        self.assertEqual(buds.select_model({"Name": "My earbuds", "Modalias": "bluetooth:v0075pA013d0001"}), 10)
        with self.assertRaises(buds.MonitorError):
            buds.select_model({"Name": "Galaxy Buds3 FE"})

    def test_bluez_get_managed_objects_and_disconnected_guard(self):
        mac = "D0:56:FB:72:03:6E"
        props = {"Address": {"data": mac}, "Connected": {"data": True},
                 "UUIDs": {"data": [buds.SAMSUNG_SPP]}, "Adapter": {"data": "/org/bluez/hci0"}}
        objects = {"/org/bluez/hci0/dev_D0_56_FB_72_03_6E": {"org.bluez.Device1": props},
                   "/org/bluez/hci0": {"org.bluez.Adapter1": {"Address": {"data": "AA:BB:CC:DD:EE:FF"}}}}
        with patch.object(buds.subprocess, "run") as run:
            run.return_value.returncode = 0
            run.return_value.stdout = buds.json.dumps({"data": [objects]})
            self.assertEqual(buds.bluez_device(mac)[1], "AA:BB:CC:DD:EE:FF")
            props["Connected"]["data"] = False
            run.return_value.stdout = buds.json.dumps({"data": [objects]})
            with self.assertRaisesRegex(buds.MonitorError, "not connected"):
                buds.bluez_device(mac)

    def test_rfcomm_sends_only_explicit_noise_command_and_cleanup(self):
        # All transports are mocked; this test never accesses Bluetooth/D-Bus.
        props = {"Name": "Galaxy Buds3 Pro", "Connected": True}
        output = io.StringIO()
        with (patch.object(buds, "bluez_device", return_value=(props, None)) as device,
              patch.object(buds, "find_channel", return_value=7),
              patch.object(buds.socket, "socket") as make_socket,
              patch.object(buds.sys, "stdout", output)):
            sock = make_socket.return_value.__enter__.return_value
            sock.recv.side_effect = [frame(0x61, extended_payload()), frame(0x42, b"\x78\x02"), b""]
            with patch.object(buds.select, "select", side_effect=[([sock], [], []), ([sock, 0], [], []), ([sock], [], [])]), \
                 patch.object(buds.os, "read", side_effect=[b"noise 2\n"]):
                with self.assertRaisesRegex(buds.MonitorError, "connection closed"):
                    buds.monitor("AA:BB:CC:DD:EE:99")
            sock.connect.assert_called_once_with(("AA:BB:CC:DD:EE:99", 7))
            sock.send.assert_not_called()
            sock.sendall.assert_called_once_with(bytes.fromhex("fd 04 00 78 02 b2 a1 dd"))
            self.assertEqual(device.call_count, 2)
            make_socket.return_value.__exit__.assert_called_once()
        lines = output.getvalue().splitlines()
        self.assertEqual(len(lines), 3)
        self.assertEqual(buds.json.loads(lines[0])["left"], 88)
        self.assertEqual(buds.json.loads(lines[1]), {"noiseControl": 0})
        self.assertEqual(buds.json.loads(lines[2]), {"noiseControl": 2})


if __name__ == "__main__":
    unittest.main()
