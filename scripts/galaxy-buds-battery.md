# Galaxy Buds battery provider

Feasible from the upstream protocol: Galaxy Buds3 Pro is explicitly supported
as `Models.Buds3Pro = 10` (SM-R630). It shares modern framing and the Samsung
SPP UUID with Buds2 Pro (6) and Buds FE (7), **but not their entire extended
status layout**. Buds3/3 Pro charging is at payload offset 42; FE uses 43;
Buds2 Pro uses 43 starting at revision 11. Live protocol measurements on the
user's Buds3 Pro (D0:56:FB:72:03:6E, firmware revision 4) are recorded below.

## Exact upstream sources

Reviewed GalaxyBudsClient commit
[`754b6fdfb1c151b022cece775c8aaad4eb185afa`](https://github.com/timschneeb/GalaxyBudsClient/tree/754b6fdfb1c151b022cece775c8aaad4eb185afa).
Line ranges below refer to that commit, read from a checkout outside this repo.

| Source | Lines | Finding |
| --- | --- | --- |
| [Model/Constants.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Model/Constants.cs#L14-L19) | 14–19, 203–228, 305–317 | Samsung SPP `2e73a4ad-332d-41fc-90e2-16bef06523f2`; model IDs; placement 0 means disconnected. |
| [Model/Specifications/Buds3ProDeviceSpec.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Model/Specifications/Buds3ProDeviceSpec.cs#L40-L67) | 40, 51–54, 66–67 | Charging support, explicit Buds3 Pro model, Samsung UUID, modern SOM/EOM. |
| [Buds2ProDeviceSpec.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Model/Specifications/Buds2ProDeviceSpec.cs#L48-L64), [BudsFeDeviceSpec.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Model/Specifications/BudsFeDeviceSpec.cs#L42-L58) | 48–51, 63–64; 42–45, 57–58 | Same UUID and framing for Buds2 Pro and FE. |
| [Message/SppMessageEnums.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Message/SppMessageEnums.cs#L126-L128) | 126–128, 288–295 | STATUS_UPDATED `0x60`, EXTENDED_STATUS_UPDATED `0x61`, SOM `0xFD`, EOM `0xDD`. |
| [Message/SppMessage.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Message/SppMessage.cs#L69-L105) | 24–35, 69–105, 139–177 | Two-byte little-endian header; low 10 bits count ID + payload + two CRC bytes; `0x2000` fragment flag and `0x1000` type flag are interpreted, while other high bits are tolerated. CRC covers ID/payload and is transmitted little-endian. |
| [Utils/Crc16.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Utils/Crc16.cs#L35-L55) | 10–32, 35–55 | CRC16-CCITT polynomial `0x1021`, initial 0; independent sample ending in CRC bytes `0F F3`, used in tests. |
| [Message/Decoder/StatusUpdateDecoder.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Message/Decoder/StatusUpdateDecoder.cs#L70-L97) | 70–97 | Payload: revision 0, left 1, right 2, placement 5, case 6, charging 7. Charging masks: left `0x10`, right `0x04`, case `0x01`. |
| [Message/Decoder/ExtendedStatusUpdateDecoder.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Message/Decoder/ExtendedStatusUpdateDecoder.cs#L199-L208) | 199–208, 261–276, 562–592, 602–652 | Payload: revision 0, left 2, right 3, placement 6, case 7. Buds3/Pro reader starts at 34, consumes seven fields through 40, head tracking 41, charging 42. FE has an additional field; Buds2 Pro has revision gates. Same charging masks. |
| [Interface/ViewModels/Controls/EarbudCompactStatusUnitViewModel.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Interface/ViewModels/Controls/EarbudCompactStatusUnitViewModel.cs#L51-L58) | 51–58 | Case values 0 or >100 are unavailable; disconnected earbuds are not online. |
| [GalaxyBudsClient.Platform.Linux/BluetoothService.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient.Platform.Linux/BluetoothService.cs#L187-L209), [BluetoothSocket.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient.Platform.Linux/BluetoothSocket.cs#L57-L80) | 187–209, 239–248; 57–80 | Upstream registers a BlueZ client profile, calls ConnectProfile(UUID), and receives the fd in NewConnection. It delegates SDP/channel discovery to BlueZ; no fixed Buds3 Pro channel. |
| [App.axaml.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/App.axaml.cs#L206-L210), [HomePageViewModel.cs](https://github.com/timschneeb/GalaxyBudsClient/blob/754b6fdfb1c151b022cece775c8aaad4eb185afa/GalaxyBudsClient/Interface/ViewModels/Pages/HomePageViewModel.cs#L42-L46) | 206–210, 225–241; 42–46 | No status request in the main connect handler; status updates follow changes. Upstream sends manager information after receiving extended status. This helper sends only explicit noise-control commands. |

## Implementation and scope

- `galaxy-buds-battery.py`: Python stdlib plus the installed `busctl`. Reads
  BlueZ's cached Device1 Connected/UUIDs/Name/Modalias through GetManagedObjects.
  Discovers the channel with an SDP ServiceSearchAttributeRequest over L2CAP
  PSM 1, searching the exact Samsung UUID and attribute `0x0004`
  (ProtocolDescriptorList), including continuation handling. Connects one raw
  RFCOMM socket to the returned channel, bound to the device's local adapter.
  Advertised UUIDs alone cannot provide the channel. No `sdptool`, channel
  guessing, profile registration, or profile unregistration is used.
- This differs from upstream's BlueZ Profile1 fd handoff because Gio is not
  Python stdlib. The SDP constants also match local
  `/usr/include/bluetooth/sdp.h` lines 394–395 (request/response `0x06/0x07`).
- Models supported here are Buds3 Pro, Buds3, Buds2 Pro and Buds FE. Unknown
  models fail explicitly. Product `bluetooth:v0075pA013…` maps to Buds3 Pro
  using the user's live identification, **not an upstream product-ID table**.
- `GalaxyBudsBatteryProvider.qml` uses the existing `watchedDevice`,
  `setVendorBatteries`, `clearVendorBatteries`, and `normalizeMac` API without
  changing it. Eligibility requires connected plus Galaxy Buds in either the
  alias or original remote deviceName; the helper additionally verifies the
  Samsung UUID and model. This handles an alias rename while retaining the
  original remote name. A device whose original name and alias are both
  renamed beyond recognition will not launch automatically.
- JSON emits percentages or null, and independent boolean/null charging
  flags. QML omits null levels and normalizes percentages to 0–1, labelled
  Left/Right/Case. Missing charging bytes remain unknown. Unknown case 0/255
  and disconnected earbud levels become null; a reported 0% on a connected
  earbud is retained.
- Closing details, switching devices or losing the connection immediately
  clears entries, sends SIGTERM, and waits for exit before starting another
  helper. A 2-second SIGKILL fallback bounds shutdown. Socket/file context
  managers close normally on SIGTERM/INT. A per-user/MAC flock also prevents
  manual and UI monitors competing. Unexpected exit backs off 30 seconds,
  including across closing/reopening details.

## Noise control and helper contract

The helper accepts newline-terminated stdin commands `noise N` for N=0..3.
It sends exactly one frame, message 0x78 (NOISE_CONTROLS), for each valid
command. Other input is ignored with one stderr line; stdin EOF only disables
command input. Stdout remains one compact JSON object per line: battery
objects keep their existing fields, while mode updates are separate
`{"noiseControl":N}` objects (0 Off, 1 ANC/noise reduction, 2 Ambient sound,
3 Adaptive). Modes are reported from extended status 0x61 payload[12], change
notification 0x77 payload[0], and acknowledgement 0x42 with payload `78 NN`.
The model gate matches battery support: Buds2 Pro, FE, Buds3 and Buds3 Pro.

Live capture on 2026-10-16: 0x61 arrived about 0.1 s after RFCOMM connect with
no request; payload[12] reported mode 1, then 3 after selecting Adaptive.
Touch-and-hold changes emitted 0x77. A mode command was acknowledged about
0.4 s later by 0x42 payload `78 NN`. The four mode frames are verified in the
offline tests. SDP remains a metadata query; RFCOMM sends occur only after an
explicit stdin command.

## Validation and live testing

Run offline tests and lint from the repo:

```sh
python3 -B scripts/test_galaxy_buds_battery.py
qmllint -I /usr/lib/qt6/qml components/GalaxyBudsBatteryProvider.qml components/BluetoothBatteryService.qml
```

Offline tests cover a known upstream CRC example, synthetic
Buds3 Pro/status frames, individual charging flags, missing values, model
offsets, all stream split points, coalescing/corruption, 10-bit lengths,
fragments, SDP records/continuation, model identification, the connected guard,
and an RFCOMM connection that sends only the commanded mode frame with cleanup.
Both QML files lint clean.
An isolated offscreen QML harness with a synthetic helper passed watch gating,
remote-name/alias detection, JSON publication, close/disconnect clearing,
reconnect, and failure backoff across close/reopen. The harness itself logged
sandbox IPC denial and an offscreen/Wayland environment warning; it used a
separate runtime directory and did not load the desktop shell or lock screen.
The newest desktop log, `/run/user/1001/quickshell/by-id/cmj47psgmt/log.log`,
was checked after the final QML save for a fresh `Configuration Loaded` and
no new WARN/ERROR entries.

The real live command was attempted, but printed **no JSON** and exited 1:

```text
galaxy-buds-battery: BlueZ query failed: Failed to connect to system scope bus via local transport: Operation not permitted (consider using --machine=<user>@.host --user to connect to bus of other user)
```

This failed at system D-Bus, before SDP or RFCOMM socket creation. No device
commands, disconnects or reconnects were performed. To test outside the sandbox,
connect the buds normally, **close their detail view first** to release its
monitor, then run:

```sh
python3 scripts/galaxy-buds-battery.py D0:56:FB:72:03:6E
```

Use Ctrl+C to close the socket. Alternatively, open Control Center → Bluetooth
→ Galaxy Buds3 Pro details and look for Left/Right/Case entries. A failure keeps
the existing single BlueZ/UPower battery fallback.

Risks: audio coexistence on this device cannot be confirmed in the sandbox;
another Samsung SPP client may occupy the channel. Raw Bluetooth sockets may be
denied by local policy. A firmware that requires additional application
handshaking may not sustain passive updates; this helper does not send manager
information or an undocumented status request, and exits if no initial status
arrives within 20 seconds. Case battery can legitimately be unavailable when
the case is closed/out of range. Fragmented statuses are skipped. The BlueZ
connected check avoids intentional reconnection, but a device disappearing
between that check and the socket connect remains a timing race.
