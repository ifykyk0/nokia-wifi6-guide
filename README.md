# Nokia Wi-Fi 6 (802.11ax) Enable Guide

Enable **802.11ax (Wi-Fi 6)** on a Nokia `AAP321NK` mesh node that is
stuck in 802.11ac mode, without shell access to the target node.

The method uses the TR-069 vendor configuration download path: the node
accepts a small `CFG` delta package, applies it immediately, and keeps it
across reboots. It is useful when a normal `SetParameterValues` on
`InternetGatewayDevice.LANDevice.1.WLANConfiguration.*.Standard` is
rejected with SOAP Fault **9005**.

> **Use only on devices you own or are explicitly authorized to manage.**
> You are changing radio configuration. A wrong package can leave a node
> without Wi-Fi. Keep a rollback package ready.

---

## Contents

- [Tested setup](#tested-setup)
- [Why a config file instead of SetParameterValues](#why-a-config-file-instead-of-setparametervalues)
- [How it works](#how-it-works)
- [Screenshots](#screenshots)
- [Requirements](#requirements)
- [Exact sequence](#exact-sequence)
- [The CFG package format](#the-cfg-package-format)
- [WLAN instance layout](#wlan-instance-layout)
- [Verifying Wi-Fi 6](#verifying-wi-fi-6)
- [Rollback](#rollback)
- [Troubleshooting](#troubleshooting)
- [Security and cleanup](#security-and-cleanup)
- [Repository layout](#repository-layout)

---

## Tested setup

| Item | Value |
|---|---|
| Device | Nokia `AAP321NK` mesh node |
| Hardware | `3TN00880ABAA` (same for the reference node) |
| Firmware | `3TN00892IJMK14` (same for both nodes) |
| Radios | 2.4 GHz + 5 GHz, 10 `WLANConfiguration` instances |
| Management | TR-069 (TR-098 data model), CWMP port `7547` |
| Config tool | `cfgcli` (root shell) |
| Radio tool | `iw`, `hostapd`, `hostapd_cli` |

The names, addresses, serial numbers and MAC addresses in this guide are
**placeholders**. Replace them with your own values.

```
192.168.1.1      gateway / mesh controller
192.168.1.3      target node  (the node to upgrade)
192.168.1.4      reference node (root SSH, used for verification)
192.168.1.50     PC running the fake ACS
```

---

## Why a config file instead of SetParameterValues

On the affected node, reading the WLAN parameters works, but writing
them does not:

```text
SPV InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.Standard
    -> SOAP Fault 9005
```

Fault 9005 is a CWMP "invalid parameter" style rejection: the parameter
is writable in the data model, but this firmware blocks remote writes to
the WLAN `Standard` object. Reading it shows the actual limitation:

```sh
cfgcli -g InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.Standard
# b,g,n          <- 2.4 GHz radio: no ax
cfgcli -g InternetGatewayDevice.LANDevice.1.WLANConfiguration.5.Standard
# a,n,ac         <- 5 GHz radio: no ax
```

The same firmware on a reference node already uses:

```text
2.4 GHz: b,g,n,ax
5 GHz:   a,n,ac,ax
```

So this is a configuration issue, not a hardware or firmware limitation.

The workaround is the **vendor configuration file download** that the
TR-069 client also supports. A config delta is applied locally by the
node and is not subject to the WLAN parameter write block.

---

## How it works

1. The node periodically sends a CWMP `Inform` to its configured ACS, or
   you trigger it with a **Connection Request** (HTTP Digest on port
   `7547`).
2. A fake ACS answers the session and sends a `Download` RPC with file
   type `3 Vendor Configuration File`.
3. The node downloads a USTAR tar named however you like, but containing
   exactly one member called `CFG`.
4. `CFG` starts with `#!file_type=cfg_update_remote` and then contains
   `path=value` lines.
5. The node's config manager validates the package, writes it to its
   local config store, regenerates `hostapd` configuration, and applies
   the new standards. In our test it rebooted once and came back with
   Wi-Fi 6 enabled.
6. The delta is stored in the node's own config database, so it survives
   reboots.

---

## Screenshots

The mesh layout in the Nokia web UI and mobile app:

| Web UI | Mobile app |
|---|---|
| <img src="docs/images/network-map-web.png" alt="Nokia web UI network map" width="520"> | <img src="docs/images/network-map-mobile.png" alt="Nokia mobile app network map" width="210"> |

The dashboard view (SSIDs redacted):

<img src="docs/images/web-ui-overview.png" alt="Nokia web UI overview" width="820">

Before the change, an iPhone connected to the target node reported
**Wi-Fi 5 (802.11ac)**. SSID and IP addresses are redacted:

<img src="docs/images/iphone-wifi5-before.png" alt="iPhone Wi-Fi details showing 802.11ac" width="280">

Neighboring AP view before the fix. Rows for the reference node already
show `ax`; rows for the target still show `ac`/`n`. SSIDs and MAC
addresses are redacted; the `WiFi mode` column is what matters:

<img src="docs/images/wifi-statistics-before-after.png" alt="Wi-Fi statistics before the fix" width="900">

### Before and after on iPhone

The same iPhone was used before and after the change. Both mesh nodes
reported **Wi-Fi 5 (802.11ac)** before; after applying the delta the same
nodes report **Wi-Fi 6 (802.11ax)**. SSIDs, IP addresses and router
addresses are redacted.

| Node | Before — Wi-Fi 5 | After — Wi-Fi 6 |
|---|---|---|
| Node A | <img src="docs/images/iphone-wifi5-node-a.png" alt="Node A before: Wi-Fi 5 (802.11ac)" width="220"> | <img src="docs/images/iphone-wifi6-node-a.png" alt="Node A after: Wi-Fi 6 (802.11ax)" width="220"> |
| Node B | <img src="docs/images/iphone-wifi5-node-b.png" alt="Node B before: Wi-Fi 5 (802.11ac)" width="220"> | <img src="docs/images/iphone-wifi6-node-b.png" alt="Node B after: Wi-Fi 6 (802.11ax)" width="220"> |

The neighboring AP view after the fix reports `ax` for every row. SSIDs
and MAC addresses are redacted; the `WiFi mode` column is the point:

<img src="docs/images/wifi-statistics-after.png" alt="Wi-Fi statistics after the fix: all rows show ax" width="900">

After applying the delta, all target radios report `ax` and their beacons
contain `HE capabilities` (see [Verifying Wi-Fi 6](#verifying-wi-fi-6)).

---

## Requirements

- A target node reachable on the LAN.
- The target's TR-069 **Connection Request** endpoint reachable
  (normally `http://TARGET_IP:7547`), plus its CR username/password.
- The target's serial number (used to avoid serving the package to the
  wrong node).
- **Root SSH on at least one node** is strongly recommended for
  verification and rollback. The guide uses a reference node to scan
  the target's beacons.
- On the PC: Python 3.8+ (or the prebuilt `wifi6tool.exe` from
  Releases), `curl`, and `ssh` if you use a tunnel.
- On a rooted node: `iw` (scan), `cfgcli`, `hostapd_cli` (optional).

> If the node's ACS URL points at a host you do not control, change it
> on the node (root) or make your fake ACS reachable at that address.
> The guide shows both a direct setup and a reverse-tunnel setup.

---

## Exact sequence

### Step 0 — collect the target values

On a rooted node or through the controller, read:

```sh
cfgcli -g InternetGatewayDevice.DeviceInfo.SerialNumber
cfgcli -g InternetGatewayDevice.ManagementServer.URL
cfgcli -g InternetGatewayDevice.ManagementServer.ConnectionRequestURL
cfgcli -g InternetGatewayDevice.ManagementServer.ConnectionRequestUsername
cfgcli -g InternetGatewayDevice.ManagementServer.ConnectionRequestPassword
```

Example placeholder output:

```text
SerialNumber          = ANKAPBA000000001
ManagementServer.URL  = http://192.168.1.50:7754/
CR URL                = http://192.168.1.3:7547
CR username           = acsuser
CR password           = acspass
```

If the CR credentials are not known and you have root, set them to known
values first:

```sh
cfgcli -s InternetGatewayDevice.ManagementServer.ConnectionRequestUsername acsuser
cfgcli -s InternetGatewayDevice.ManagementServer.ConnectionRequestPassword acspass
```

Record the current standards so you can roll back:

```sh
for i in 1 2 3 4 5 6 7 8 9 10; do
  printf '%s ' "$i"
  cfgcli -g InternetGatewayDevice.LANDevice.1.WLANConfiguration.$i.Standard
done
```

### Step 1 — build the delta package

From this repository:

```sh
python tools/build_cfg_tar.py -o ax_delta.tar
```

or with the single-file tool:

```text
wifi6tool.exe build -o ax_delta.tar
```

Expected output:

```text
wrote ax_delta.tar (10240 bytes), member 'CFG', 10 parameters
--- package content ---
#!file_type=cfg_update_remote
InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.Standard=b,g,n,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.2.Standard=b,g,n,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.3.Standard=b,g,n,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.4.Standard=b,g,n,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.5.Standard=a,n,ac,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.6.Standard=a,n,ac,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.7.Standard=a,n,ac,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.8.Standard=a,n,ac,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.9.Standard=a,n,ac,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.10.Standard=a,n,ac,ax
```

Verify the tar layout:

```sh
tar tvf ax_delta.tar
# -rw-r--r-- 0/0 610 1970-01-01 00:00 CFG
```

> **Member name matters.** Use `CFG`, uppercase, exactly. A probe with a
> member named `cfg_update_remote` was rejected by the node with fault
> **9018**. Multi-member tars are accepted, but only the `CFG` member is
> used for this path, so keep it simple: one member.

### Step 2 — serve the package

#### Option A: direct (PC reachable from the target LAN)

```sh
python tools/fake_acs.py --plain --port 7754 \
  --serial ANKAPBA000000001 \
  --download http://192.168.1.50:7754/ax_delta.tar \
  --download-type "3 Vendor Configuration File" \
  --serve-dir .
```

Equivalent with the bundled tool:

```text
wifi6tool.exe serve --plain --port 7754 ^
  --serial ANKAPBA000000001 ^
  --download http://192.168.1.50:7754/ax_delta.tar ^
  --download-type "3 Vendor Configuration File" ^
  --serve-dir .
```

#### Option B: reverse tunnel through the gateway

Use this when the target can only reach the ACS URL on the gateway
address, but the fake ACS runs on your PC.

On the PC:

```sh
ssh -N -R 0.0.0.0:7754:127.0.0.1:7754 root@192.168.1.1
```

Then point the Download URL at the gateway:

```sh
python tools/fake_acs.py --plain --port 7754 \
  --serial ANKAPBA000000001 \
  --download http://192.168.1.1:7754/ax_delta.tar \
  --download-type "3 Vendor Configuration File" \
  --serve-dir .
```

If the gateway firewall drops the port, open it temporarily only for the
LAN zone, and remove the rule afterwards. Example (OpenWrt-style):

```sh
# temporary, remove after the test
iptables -I INPUT -i br-lan -p tcp --dport 7754 -j ACCEPT
```

Keep the ACS running. It logs every request to `acs_log.txt` and to the
console.

### Step 3 — trigger the target

```sh
curl --digest -u acsuser:acspass http://192.168.1.3:7547/
```

A `200` means the node accepted the Connection Request and started a
CWMP session. Watch the ACS log:

```text
POST / ... BODY: <cwmp:Inform> ... SerialNumber ... ANKAPBA000000001
  serial='ANKAPBA000000001'
  -> InformResponse
  -> Download http://192.168.1.50:7754/ax_delta.tar (3 Vendor Configuration File)
GET /ax_delta.tar ... serving file ... (10240 bytes)
...
<cwmp:TransferComplete>
<FaultCode>0</FaultCode>
```

`FaultCode 0` means the node accepted and applied the package.

> Only one node should connect while the ACS is running. The `--serial`
> filter prevents serving the package to another node, but their sessions
> still appear in the log. Stop the ACS when finished.

### Step 4 — wait for apply / reboot

The node may reboot automatically after applying the config (about 50
seconds in our test). Do not power-cycle it while it is writing its
config. Confirm it is back:

```sh
ping -c 1 192.168.1.3
```

### Step 5 — verify from the reference node

Scan from another rooted node that has a radio on the same band:

```sh
# 2.4 GHz
iw dev ath0 scan 2>/dev/null > /tmp/scan24.txt

# 5 GHz
iw dev ath1 scan 2>/dev/null > /tmp/scan5.txt
```

Find the target's BSSIDs and look for `HE capabilities`:

```sh
awk '
  /^BSS /{ mac=$2; show=(mac ~ /^aa:bb:cc:00:00:/) }
  show && (/^BSS / || /SSID:/ || /freq:/ ||
           /HT capabilities/ || /VHT capabilities/ || /HE capabilities/) {print}
' /tmp/scan24.txt
```

Expected result per band:

```text
BSS aa:bb:cc:00:00:09(on ath0)
    freq: 2437
    SSID: HomeWiFi
    HT capabilities:
    VHT capabilities:
    HE capabilities:          <- 802.11ax present
```

`HT + VHT + HE` together is normal: the node keeps backward compatibility
for older clients.

You can also inspect the generated hostapd config on the target if you
have root:

```sh
grep -iE 'ieee80211ax|ieee80211ac|hw_mode' /var/run/hostapd-ath0.conf
# ieee80211ac=1
# ieee80211ax=1
```

or read the stored value:

```sh
cfgcli -g InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.Standard
# b,g,n,ax
```

### Step 6 — confirm persistence

Reboot the target once and repeat the scan. The standards should still
show `ax` and the beacon should still advertise HE. In our test the
change survived a reboot because the delta was written to the node's
config store.

---

## The CFG package format

```
USTAR tar
└── CFG                      one member, name exactly "CFG"
    ├── #!file_type=cfg_update_remote
    ├── InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.Standard=b,g,n,ax
    ├── ...
    └── InternetGatewayDevice.LANDevice.1.WLANConfiguration.10.Standard=a,n,ac,ax
```

Rules observed on this firmware:

| Rule | Result |
|---|---|
| USTAR tar, single member `CFG` | accepted, FaultCode 0 |
| Delta header `#!file_type=cfg_update_remote` | required |
| `path=value` lines, one per line | applied in order |
| Member named `cfg_update_remote` | rejected, fault 9018 |
| Multi-member tar containing `CFG` | accepted; `CFG` is the trigger |
| Package delivered as `3 Vendor Configuration File` | accepted |
| Encrypted full config (`.cfg` container) | also accepted, but risky |

The node also classifies other packages (`PRE`, `WEB`, `VDR`, `CRT`),
which is why keeping only `CFG` avoids ambiguity. The TR-069 client log
shows the decision:

```text
tr_dpoe_valid_config_file()@../interface/xml/tr_lib.c:2589 => config file is CFG file
lib_download_complete()@../interface/xml/tr_lib.c:2779 => write config file to zeroman success ifreboot=0
```

---

## WLAN instance layout

Both the target and the reference node use ten instances:

| Instance | Band | Typical standard |
|---|---|---|
| `1`–`4` | 2.4 GHz | `b,g,n,ax` |
| `5`–`10` | 5 GHz | `a,n,ac,ax` |

Verify on your own hardware before applying:

```sh
for i in 1 2 3 4 5 6 7 8 9 10; do
  printf '%2d  ' "$i"
  cfgcli -g InternetGatewayDevice.LANDevice.1.WLANConfiguration.$i.SSID
  cfgcli -g InternetGatewayDevice.LANDevice.1.WLANConfiguration.$i.Standard
done
```

If your firmware uses a different split, adjust `--two-g` and `--five-g`
(or edit `examples/ax_delta.cfg`). Do **not** blindly apply instances
that do not exist; the 9005 block is not the only validation the node
performs.

---

## Verifying Wi-Fi 6

Use `examples/verify_wifi6.sh` on a rooted reference node:

```sh
sh verify_wifi6.sh ath0 ath1
```

Or run against one saved scan:

```sh
iw dev ath0 scan 2>/dev/null | grep -E \
  '^BSS|SSID:|freq:|HE capabilities|VHT capabilities|HT capabilities'
```

Interpretation:

| Beacon contents | Meaning |
|---|---|
| HT only | 802.11n |
| HT + VHT | 802.11ac (the original problem) |
| HT + VHT + HE | 802.11ax (fixed) |

A client will only show the "Wi-Fi 6" label if the client itself supports
802.11ax. Older clients keep connecting through ac/n/g/b; that is
expected.

---

## Rollback

Create a delta with the original values and apply it the same way:

```sh
python tools/build_cfg_tar.py -o rollback.tar \
  --two-g-standard b,g,n --five-g-standard a,n,ac
```

Serve `rollback.tar` with the same ACS command and trigger the CR again.
The node will regenerate hostapd without `ieee80211ax=1`.

---

## Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `SPV ...WLANConfiguration.*.Standard` → 9005 | Expected; use the config-file path in this guide. |
| CR returns `401` | Wrong CR username/password. Read or set them with `cfgcli` (root). |
| CR returns `200` but no Inform in ACS log | ACS URL or port unreachable from the node; check tunnel/firewall. |
| Download `FaultCode 9018` | Wrong package. Member must be `CFG`, USTAR format, header present. |
| Download `FaultCode 0` but no `ax` | Check the actual instance numbers; some models split bands differently. |
| Beacon still shows HT+VHT only | The target was not the node you scanned, or the delta targeted the wrong instances. |
| `iw dev wlan0 scan` → `EPERM` | Scan from a different radio/interface (`ath0`/`ath1`), or use a reference node. |
| Node does not come back after apply | Wait longer (about 1 minute), then check power/LEDs; use serial console if available. |
| Mesh controller overwrites the setting | Re-apply the delta, or disable auto-provisioning for the test window. |

Useful logs:

```sh
tail -f /logs/tr.log
grep -aE 'config file is|write config file to zeroman|fault code=' /logs/tr.log
```

> Never run `checkmesh.sh` while debugging unless you intend to reboot
> the node. It reboots the device.

---

## Security and cleanup

The fake ACS is a lab tool and has **no authentication**. It accepts
whatever CPE connects to it. Do not expose it to the internet.

After the test:

1. Stop the fake ACS (`Ctrl+C`).
2. Remove temporary firewall rules.
3. Close the reverse tunnel.
4. Remove any temporary second SSH daemon.
5. Keep the node's original ACS URL, or point it back at your real ACS.
6. Use key-only SSH; do not leave passwordless root logins enabled.

The guide deliberately contains no device credentials, serial numbers,
MAC addresses, SSIDs, passwords, or private keys. Replace every
placeholder with your own values.

---

## Repository layout

```text
.
├── README.md
├── LICENSE
├── docs/
│   ├── DEEP-DIVE.md          # investigation notes and protocol details
│   └── images/               # sanitized screenshots used by this guide
├── examples/
│   ├── ax_delta.cfg          # human-readable delta template
│   └── verify_wifi6.sh       # beacon scan helper
├── tools/
│   ├── fake_acs.py           # minimal TR-069 ACS
│   ├── build_cfg_tar.py      # CFG tar builder
│   ├── wifi6tool.py          # single entry point (also built as .exe)
│   ├── build_release.ps1     # exe + zip builder
│   └── requirements-build.txt
└── release/                  # created by build_release.ps1 (not committed)
```

The prebuilt `wifi6tool.exe` is attached to GitHub Releases. Build it
yourself with:

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1
```

---

## Related repositories

- **[nokia-aap321nk-wifi-optimization](https://github.com/ifykyk0/nokia-aap321nk-wifi-optimization)** -
  read-only audit, measured Wi-Fi tuning (2.4 GHz/5 GHz, 160 MHz, band
  steering), drift checks, and an optional Wi-Fi Calling (VoWiFi) over IPv6
  fix with scripts and rollback.
- **[nokia-wifi6-oneclick](https://github.com/ifykyk0/nokia-wifi6-oneclick)** -
  one-command flow that wraps the TR-069 CFG method used in this guide.

---

## License

MIT. See [LICENSE](LICENSE).

This project is not affiliated with Nokia. Nokia and the device model
names are trademarks of their respective owners.
