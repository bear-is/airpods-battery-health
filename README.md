# AirPods Health

A System Settings pane that shows AirPods battery health the way iPhone shows its own:
maximum capacity, cycle count, a life-history graph, and an Advanced section with every
report the AirPods send. It's a homemade take on the battery check Apple Store staff run.

Tested with AirPods Pro 2 (USB-C, buds A2698, case A2968) on macOS 27.2.

## Build it with an AI

Clone this repo, open your AI coding agent (Claude Code, etc.) in the folder, and ask:

> Build and install this on my Mac by following README.md. Run `./build.sh`, then `./install.sh`
> (it asks for my admin password once), then tell me to open System Settings → AirPods Battery.

Needs an Apple silicon Mac with Xcode or the Command Line Tools (for `swiftc`). Connect your
AirPods to the Mac at least once after installing so there's data to show.

## Install

```bash
./build.sh
```

```bash
./install.sh
```

`install.sh` puts the pane in `~/Library/PreferencePanes` and installs a background copy job
(needs your admin password). Open System Settings and pick **AirPods Battery** at the bottom of
the sidebar. If System Settings was already open, quit and reopen it. `./uninstall.sh` removes both.

The numbers come from the last time your AirPods connected to this Mac. To check another set,
pair it with the Mac, open the case, and wait a minute.

## How it works

Every time AirPods connect, macOS's accessory updater (`uarpd`) asks them for metric packages
and saves Apple-decoded JSON copies here (root-only, about a week kept):

```
/var/db/accessoryupdater/uarpd/sysdiagnose/assets/metrics/<event>/<model>-<part serial>-<date>-<event>.log
```

The copy job (`support/sync.sh`, launchd `local.airpodshealth.sync`, every 5 minutes and
whenever a new health record lands) mirrors that folder to
`~/Library/Application Support/AirPodsHealth/metrics` and keeps old copies, so history builds up
past a week. It also saves `system_profiler SPBluetoothDataType -json` as `devices.json`. That file
maps each part's serial number to its AirPods set and to left, right or case.

`airpods_health.py` is a terminal version that reads the root-only folder directly with `sudo`.

## Findings

- **Transport.** AirPods push metrics over UARP (Apple's accessory update protocol), not over the
  AACP battery channel LibrePods documents. On connect each bud offers about 10 dynamic assets
  tagged `MTIC` (UARP 0x0005 offer, host 0x000d accept, host 0x0006 data request, accessory
  0x0007 data response). The host can also request an asset by tag (0x0011).
- **Format.** Each MTIC is a UARP SuperBinary. Payload metadata TLV `0x20158200` is the model
  number and `0x20158201` is the event ID. The payload is a packed little-endian record.
- **Schema.** Field layouts (TMAP: event ID → field name, size and type) ship inside the public
  AirPods firmware. The URL is in `/System/Library/AssetsV2/com_apple_MobileAsset_UARP_<case model>/*.xml`.
  `firmware.uarp` contains `TMAP` payloads, which are NSKeyedArchiver plists.
- **Battery health.** Buds send event `0x00090000` `AccessoryBatteryHealthV4Metric` (1015 bytes):
  `capacity_mAh`, `cycle_count`, six capacity checkpoints (day, mAh, cycles), temperatures,
  voltages and brownouts. The case sends event `0x00080001` `AccessoryCase.healthV3Metric`,
  but its `capacity_mAh` is a fixed number, so only its cycle count is useful.
- **Left and right.** `bud_side` 2 is left and 1 is right. This was checked against the buds' own
  `serial_number_left` field and macOS's labels.
- **Day counters.** `time_in_field_days` starts when the part was first powered on, not when it
  was put in your set, so a replacement part shows extra days.
- **iPhone.** iPhone `uarpd` does the same thing. A sysdiagnose (with Apple's Bluetooth logging
  profile) includes raw `logs/UARPEndpointPacketCaptures/*.pcap` but not the decoded files.
- **USB-C case.** Over USB-C the case shows up as HID (VID 0x05AC, PID 0x139E) with a 64-byte
  vendor input report that sent nothing during testing.

## Layout

- `Sources/Shared`: data loading (`Store.swift`) and the SwiftUI view (`HealthView.swift`)
- `Sources/Pane`: `NSPreferencePane` wrapper
- `Sources/Snapshot`: renders the view to a PNG for testing (`build/snapshot out.png --dir <data> [--advanced]`)
- `support/`: copy job script and launchd plist
- `research/`: the reverse-engineering scripts (pcap/UARP/SuperBinary/TMAP decoders, sysdiagnose
  puller, USB HID reader). Captures and firmware aren't in the repo: they contain serial numbers
  or are Apple's files.

## Ideas not built

- Ask the AirPods for fresh data directly (UARP 0x0011 over a Pi with BlueZ), like Apple's in-store tool.
- A desktop widget.

## License

MIT. Not affiliated with or endorsed by Apple. AirPods is a trademark of Apple Inc.
