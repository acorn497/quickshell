#!/usr/bin/env python3
"""Pair and connect one BlueZ device with a client-owned pairing agent."""

import argparse
import json
import os
import re
import signal
import sys


DEVICE_PATH_PATTERN = re.compile(r"\A/org/bluez/hci\d+/dev_([0-9A-F]{2}_){5}[0-9A-F]{2}\Z")
AGENT_PATH = "/org/quickshell/PairingAgent"
AGENT_XML = """<node>
  <interface name="org.bluez.Agent1">
    <method name="Release"/>
    <method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
    <method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
    <method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
    <method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
    <method name="RequestAuthorization"><arg type="o" direction="in"/></method>
    <method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="Cancel"/>
  </interface>
</node>"""


def valid_device_path(path):
    return isinstance(path, str) and DEVICE_PATH_PATTERN.fullmatch(path) is not None


def agent_decision(method, args, target_path):
    device_methods = {
        "RequestPinCode", "DisplayPinCode", "RequestPasskey", "DisplayPasskey",
        "RequestConfirmation", "RequestAuthorization", "AuthorizeService",
    }
    if method in device_methods and (not args or args[0] != target_path):
        return False, None
    if method == "RequestConfirmation":
        return True, {"event": "confirm", "passkey": "%06d" % args[1]}
    if method == "DisplayPasskey":
        if args[2] == 0:
            return True, {"event": "passkey", "passkey": "%06d" % args[1]}
        return True, None
    if method == "DisplayPinCode":
        return True, {"event": "pin", "pin": args[1]}
    if method in ("RequestAuthorization", "AuthorizeService"):
        return True, None
    if method in ("RequestPinCode", "RequestPasskey"):
        return False, None
    if method in ("Release", "Cancel"):
        return True, None
    return False, None


def emit(value):
    try:
        print(json.dumps(value, separators=(",", ":")), flush=True)
    except BrokenPipeError:
        os._exit(1)


def run(device_path=None, self_test=False):
    # Importing this module for protocol tests must not initialize D-Bus.
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib

    bluez = "org.bluez"
    manager_iface = "org.bluez.AgentManager1"
    props_iface = "org.freedesktop.DBus.Properties"
    device_iface = "org.bluez.Device1"
    loop = GLib.MainLoop()
    bus = None
    reg_id = None
    registered = False
    result_code = 1
    finished = False
    watchdog_id = None

    def unregister():
        nonlocal registered, reg_id
        if bus is None:
            return
        if registered:
            try:
                bus.call_sync(bluez, "/org/bluez", manager_iface, "UnregisterAgent",
                              GLib.Variant("(o)", (AGENT_PATH,)), None,
                              Gio.DBusCallFlags.NONE, -1, None)
            except Exception:
                pass
            registered = False
        if reg_id is not None:
            try:
                bus.unregister_object(reg_id)
            except Exception:
                pass
            reg_id = None

    def finish(code):
        nonlocal finished, result_code
        if finished:
            return
        finished = True
        result_code = code
        if watchdog_id is not None:
            GLib.source_remove(watchdog_id)
        unregister()
        loop.quit()

    def error_text(err):
        return Gio.DBusError.get_remote_error(err) or str(err)

    def on_method_call(_connection, _sender, _object_path, _interface, method, parameters, invocation):
        args = parameters.unpack()
        accept, event = agent_decision(method, args, device_path)
        if event is not None:
            emit(event)
        if not accept:
            invocation.return_dbus_error("org.bluez.Error.Rejected", "Pairing request is not supported")
        elif method == "RequestPinCode" or method == "RequestPasskey":
            invocation.return_dbus_error("org.bluez.Error.Rejected", "Pairing input is not available")
        else:
            invocation.return_value(None)

    def watchdog():
        emit({"event": "error", "stage": "pair", "message": "timeout"})
        finish(1)
        return GLib.SOURCE_REMOVE

    def on_signal(_signum, _frame):
        finish(1)

    def connect_device():
        emit({"event": "paired"})
        try:
            bus.call_sync(bluez, device_path, props_iface, "Set",
                          GLib.Variant("(ssv)", (device_iface, "Trusted", GLib.Variant("b", True))),
                          None, Gio.DBusCallFlags.NONE, -1, None)
        except GLib.Error as err:
            emit({"event": "error", "stage": "connect", "message": error_text(err)})
            finish(0)
            return

        def connected(_connection, result, _user_data=None):
            try:
                bus.call_finish(result)
                emit({"event": "connected"})
            except GLib.Error as err:
                emit({"event": "error", "stage": "connect", "message": error_text(err)})
            finish(0)

        bus.call(bluez, device_path, device_iface, "Connect", None, None,
                 Gio.DBusCallFlags.NONE, 30000, None, connected, None)

    def paired(_connection, result, _user_data=None):
        try:
            bus.call_finish(result)
        except GLib.Error as err:
            if Gio.DBusError.get_remote_error(err) != "org.bluez.Error.AlreadyExists":
                emit({"event": "error", "stage": "pair", "message": error_text(err)})
                finish(1)
                return
        connect_device()

    def install_agent():
        nonlocal bus, reg_id, registered
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        node = Gio.DBusNodeInfo.new_for_xml(AGENT_XML)
        reg_id = bus.register_object(AGENT_PATH, node.interfaces[0], on_method_call, None, None)
        bus.call_sync(bluez, "/org/bluez", manager_iface, "RegisterAgent",
                      GLib.Variant("(os)", (AGENT_PATH, "DisplayYesNo")), None,
                      Gio.DBusCallFlags.NONE, -1, None)
        registered = True

    try:
        install_agent()
        signal.signal(signal.SIGTERM, on_signal)
        signal.signal(signal.SIGINT, on_signal)
        if self_test:
            unregister()
            emit({"event": "self-test", "ok": True})
            return 0

        watchdog_id = GLib.timeout_add_seconds(90, watchdog)
        paired_value = bus.call_sync(bluez, device_path, props_iface, "Get",
                                     GLib.Variant("(ss)", (device_iface, "Paired")),
                                     GLib.VariantType.new("(v)"), Gio.DBusCallFlags.NONE, -1, None)
        is_paired = bool(paired_value.unpack()[0])
        if is_paired:
            connect_device()
        else:
            bus.call(bluez, device_path, device_iface, "Pair", None, None,
                     Gio.DBusCallFlags.NONE, 60000, None, paired, None)

        if not finished:
            loop.run()
    except GLib.Error as err:
        emit({"event": "error", "stage": "agent", "message": error_text(err)})
        finish(1)
    except Exception as err:
        emit({"event": "error", "stage": "agent", "message": str(err)})
        finish(1)
    finally:
        unregister()
    return result_code


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("device_path", nargs="?")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        if args.device_path is not None:
            parser.error("--self-test does not take a device path")
        return run(self_test=True)
    if not valid_device_path(args.device_path):
        parser.error("invalid DEVICE_PATH")
    return run(device_path=args.device_path)


if __name__ == "__main__":
    sys.exit(main())
