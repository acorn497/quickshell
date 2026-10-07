#!/usr/bin/env python3
"""Read-only Galaxy Buds battery monitor (stdlib + busctl, Linux/BlueZ).

Protocol references and limitations: galaxy-buds-battery.md alongside this file.
No bytes are ever sent over the RFCOMM socket. SDP only queries service metadata.
"""

import argparse
import binascii
import fcntl
import json
import os
import re
import signal
import socket
import struct
import subprocess
import sys
import time
import uuid

SAMSUNG_SPP = "2e73a4ad-332d-41fc-90e2-16bef06523f2"
STATUS_UPDATED = 0x60
EXTENDED_STATUS_UPDATED = 0x61
BUDS2_PRO, BUDS_FE, BUDS3, BUDS3_PRO = 6, 7, 9, 10


class MonitorError(Exception):
    pass


class Stopped(Exception):
    pass


class FrameParser:
    """Modern FD/DD, 10-bit length, CRC16-CCITT (init 0, little endian).

    Length covers ID + payload + CRC, excluding SOM/header/EOM. Status frames
    are small and unfragmented; skip fragments rather than inventing a layout.
    """

    def __init__(self):
        self.buffer = bytearray()

    def feed(self, data):
        self.buffer.extend(data)
        messages = []
        while self.buffer:
            start = self.buffer.find(b"\xfd")
            if start < 0:
                self.buffer.clear()
                break
            del self.buffer[:start]
            if len(self.buffer) < 3:
                break
            header = int.from_bytes(self.buffer[1:3], "little")
            size = header & 0x3ff
            if size < 3 or header & 0xcc00:
                del self.buffer[0]
                continue
            total = size + 4
            if len(self.buffer) < total:
                break
            frame = self.buffer[:total]
            body = frame[3:-3]
            checksum = int.from_bytes(frame[-3:-1], "little")
            if frame[-1] != 0xdd or binascii.crc_hqx(body, 0) != checksum:
                del self.buffer[0]
                continue
            del self.buffer[:total]
            if not header & 0x2000:
                messages.append((body[0], bytes(body[1:])))
        return messages


def decode_batteries(message_id, payload, model=BUDS3_PRO):
    if model not in (BUDS2_PRO, BUDS_FE, BUDS3, BUDS3_PRO):
        raise MonitorError("unsupported Galaxy Buds model")
    charging_offset = None
    if message_id == STATUS_UPDATED and len(payload) >= 7:
        left, right, case, placement = payload[1], payload[2], payload[6], payload[5]
        charging_offset = 7
    elif message_id == EXTENDED_STATUS_UPDATED and len(payload) >= 8:
        left, right, case, placement = payload[2], payload[3], payload[7], payload[6]
        if model in (BUDS3, BUDS3_PRO):
            charging_offset = 42
        elif model == BUDS_FE or payload[0] >= 11:
            charging_offset = 43
    else:
        return None

    def level(value):
        return value if 0 <= value <= 100 else None

    # Case 0 is "unavailable" in GalaxyBudsClient, not a measured empty case.
    result = {"left": level(left) if placement >> 4 else None,
              "right": level(right) if placement & 15 else None,
              "case": level(case) if case else None}
    charging = payload[charging_offset] if charging_offset is not None and len(payload) > charging_offset else None
    for side, mask in (("left", 0x10), ("right", 0x04), ("case", 0x01)):
        result[side + "Charging"] = bool(charging & mask) if charging is not None else None
    return result


def bluez_device(mac):
    try:
        response = subprocess.run(
            ["busctl", "--system", "--timeout=5", "--json=short", "call",
             "org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects"],
            capture_output=True, text=True, timeout=7, check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise MonitorError(f"BlueZ query failed: {exc}") from exc
    if response.returncode:
        reason = response.stderr.strip().splitlines()
        raise MonitorError("BlueZ query failed: " + (reason[0] if reason else "busctl failed"))
    try:
        objects = json.loads(response.stdout)["data"][0]
        for path, interfaces in objects.items():
            props = interfaces.get("org.bluez.Device1", {})
            values = {key: variant["data"] for key, variant in props.items()}
            if str(values.get("Address", "")).upper() == mac:
                if values.get("Connected") is not True:
                    raise MonitorError("device is not connected")
                if SAMSUNG_SPP not in [str(value).lower() for value in values.get("UUIDs", [])]:
                    raise MonitorError("Samsung SPP service UUID not advertised")
                adapter = objects.get(values.get("Adapter", path.rsplit("/", 1)[0]), {})
                local_mac = adapter.get("org.bluez.Adapter1", {}).get("Address", {}).get("data")
                return values, local_mac
    except (ValueError, KeyError, TypeError, AttributeError) as exc:
        raise MonitorError("invalid BlueZ object response") from exc
    raise MonitorError("device not found in BlueZ")


def select_model(props):
    # A013 is observed on this user's Buds3 Pro; upstream's model ID is 10.
    # Require Samsung service discovery too (checked before reaching here).
    if str(props.get("Modalias", "")).lower().startswith("bluetooth:v0075pa013"):
        return BUDS3_PRO
    names = " ".join(str(props.get(key, "")) for key in ("Name", "Alias"))
    for name, model in (("Galaxy Buds3 Pro", BUDS3_PRO), ("Galaxy Buds2 Pro", BUDS2_PRO),
                        ("Galaxy Buds FE", BUDS_FE), ("Galaxy Buds3", BUDS3)):
        if name.lower() in names.lower():
            # Do not accidentally interpret Buds3 FE as Buds3.
            if model == BUDS3 and re.search(r"galaxy buds3\s+fe", names, re.I):
                break
            return model
    raise MonitorError("unsupported or unidentified Galaxy Buds model")


def sdp_element(data, offset=0, depth=0):
    """Decode bounded SDP data elements, preserving UUID vs integer types."""
    if depth > 16 or offset >= len(data):
        raise MonitorError("invalid SDP data element")
    descriptor = data[offset]
    kind, size_index = descriptor >> 3, descriptor & 7
    offset += 1
    if size_index < 5:
        size = 0 if kind == 0 else 1 << size_index
    else:
        width = 1 << (size_index - 5)
        if offset + width > len(data):
            raise MonitorError("truncated SDP length")
        size = int.from_bytes(data[offset:offset + width], "big")
        offset += width
    end = offset + size
    if end > len(data):
        raise MonitorError("truncated SDP data")
    if kind in (6, 7):
        value = []
        while offset < end:
            child, offset = sdp_element(data[:end], offset, depth + 1)
            value.append(child)
    elif kind in (1, 3):
        value = int.from_bytes(data[offset:end], "big")
    else:
        value = data[offset:end]
    return (kind, value), end


def channel_from_attributes(data):
    root, end = sdp_element(data)
    if end != len(data) or root[0] != 6:
        raise MonitorError("invalid SDP attribute list")
    channels = set()
    for record_kind, record in root[1]:
        if record_kind != 6 or len(record) % 2:
            raise MonitorError("invalid SDP service record")
        for index in range(0, len(record), 2):
            key, protocols = record[index:index + 2]
            if key != (1, 4) or protocols[0] != 6:
                continue
            for descriptor_kind, descriptor in protocols[1]:
                if descriptor_kind != 6 or len(descriptor) < 2:
                    continue
                protocol, channel = descriptor[:2]
                # RFCOMM UUID 0x0003; also allow the expanded Bluetooth UUID.
                rfcomm = protocol[0] == 3 and protocol[1] in (
                    3, uuid.UUID("00000003-0000-1000-8000-00805f9b34fb").int)
                if rfcomm and channel[0] == 1 and 1 <= channel[1] <= 30:
                    channels.add(channel[1])
    if len(channels) != 1:
        raise MonitorError("RFCOMM channel not found or ambiguous in Samsung SDP record")
    return channels.pop()


def find_channel(mac, local_mac=None):
    # SDP ServiceSearchAttributeRequest: exact Samsung UUID, attribute 0x0004
    # (ProtocolDescriptorList). Never guess a channel or use generic SPP.
    search = b"\x35\x11\x1c" + uuid.UUID(SAMSUNG_SPP).bytes
    request = search + struct.pack(">H", 1024) + b"\x35\x03\x09\x00\x04"
    continuation = b"\x00"
    attributes = bytearray()
    seen = set()
    with socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP) as sdp:
        sdp.settimeout(8)
        if local_mac:
            sdp.bind((local_mac, 0))
        sdp.connect((mac, 1))  # Standard SDP PSM, not an RFCOMM channel.
        for transaction in range(1, 33):
            params = request + continuation
            sdp.sendall(struct.pack(">BHH", 0x06, transaction, len(params)) + params)
            response = sdp.recv(65535)
            if len(response) < 5:
                raise MonitorError("truncated SDP response")
            pdu, tid, length = struct.unpack(">BHH", response[:5])
            if tid != transaction or length != len(response) - 5:
                raise MonitorError("invalid SDP response header")
            if pdu == 0x01:
                raise MonitorError("SDP service lookup rejected")
            if pdu != 0x07 or length < 3:
                raise MonitorError("invalid SDP service response")
            count = int.from_bytes(response[5:7], "big")
            tail = 7 + count
            if tail >= len(response) or len(response) != tail + 1 + response[tail] or response[tail] > 16:
                raise MonitorError("invalid SDP continuation")
            attributes.extend(response[7:tail])
            continuation = response[tail:]
            if continuation == b"\x00":
                return channel_from_attributes(bytes(attributes))
            if continuation in seen or len(attributes) > 65535:
                raise MonitorError("SDP continuation did not finish")
            seen.add(continuation)
    raise MonitorError("RFCOMM channel lookup exceeded continuation limit")


def monitor(mac):
    # A per-user/MAC lock prevents overlapping detail views or manual monitors
    # from competing for the single SPP connection. Keep the inode after exit.
    lock_path = f"/tmp/quickshell-galaxy-buds-{os.getuid()}-{mac.replace(':', '')}.lock"
    lock_fd = os.open(lock_path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
    with os.fdopen(lock_fd, "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise MonitorError("another battery monitor is already running for this device") from exc
        props, local_mac = bluez_device(mac)
        model = select_model(props)
        channel = find_channel(mac, local_mac)
        bluez_device(mac)  # Do not initiate a new link if disconnected during SDP.
        with socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM) as stream:
            stream.settimeout(8)
            if local_mac:
                stream.bind((local_mac, 0))
            stream.connect((mac, channel))
            stream.settimeout(1)
            parser = FrameParser()
            initial_deadline = time.monotonic() + 20
            received_status = False
            while True:
                if not received_status and time.monotonic() >= initial_deadline:
                    raise MonitorError("no battery status received within 20 s (passive read-only monitor)")
                try:
                    data = stream.recv(4096)
                except socket.timeout:
                    continue
                if not data:
                    raise MonitorError("RFCOMM connection closed")
                for message_id, payload in parser.feed(data):
                    batteries = decode_batteries(message_id, payload, model)
                    if batteries is not None:
                        received_status = True
                        print(json.dumps(batteries, separators=(",", ":")), flush=True)


def main():
    arguments = argparse.ArgumentParser(description=__doc__)
    arguments.add_argument("mac", help="connected Galaxy Buds Bluetooth MAC")
    args = arguments.parse_args()
    if not re.fullmatch(r"(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}", args.mac):
        arguments.error("MAC must have form AA:BB:CC:DD:EE:FF")

    def stop(_signum, _frame):
        raise Stopped()

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    try:
        monitor(args.mac.upper())
    except Stopped:
        return 0  # Context managers close SDP/RFCOMM and release the lock.
    except (MonitorError, OSError) as exc:
        print(f"galaxy-buds-battery: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
