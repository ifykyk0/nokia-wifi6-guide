# Deep dive: how the CFG delta path was found

This document records the investigation that led to the Wi-Fi 6 enable
package. It is intentionally generic: serial numbers, MAC addresses,
SSIDs, IP addresses and passwords are placeholders.

## Starting point

A Nokia `AAP321NK` mesh node (target, `192.168.1.3`) advertised only
802.11ac on both bands, while a second node with the same firmware and
hardware (reference, `192.168.1.4`) advertised 802.11ax. The target had
no shell access at first, so all checks were done remotely.

A radio scan from the reference node showed the target's BSSIDs with:

```text
HT capabilities:
VHT capabilities:
(no HE capabilities)
```

That is the 802.11ac signature: HT (n) plus VHT (ac), no HE (ax).

## Reading the target's data model

TR-069 reads worked:

```text
GPV ...WLANConfiguration.1.Standard  -> b,g,n
GPV ...WLANConfiguration.5.Standard  -> a,n,ac
```

Writes did not:

```text
SPV ...WLANConfiguration.1.Standard b,g,n,ax
    -> SOAP Fault 9005
```

The data model itself was readable and writable in other areas
(`ProvisioningCode` changed successfully during the tests), so the block
was specific to WLAN parameters rather than a broken CWMP session.

## Finding the accepted package format

The TR-069 client supports a local debug configuration:

```conf
LogFileName = /logs/tr.log
LogLevel    = DEBUG
LogMode     = FILE
```

With debug logging, a download of a tar package produced:

```text
tr_dpoe_valid_config_file()@../interface/xml/tr_lib.c:2589 => config file is CFG file
lib_download_complete()@../interface/xml/tr_lib.c:2779 => write config file to zeroman success ifreboot=0
```

Probes that established the format:

| Package | Result |
|---|---|
| tar member `cfg_update_remote` | fault 9018 |
| tar member `CFG`, delta content | fault 0, applied |
| tar with many members including `CFG` | fault 0, `CFG` applied |
| single-member `CFG` | fault 0, applied |

The delta content has to start with:

```text
#!file_type=cfg_update_remote
```

followed by `path=value` lines. A single WLAN line was enough to see the
change immediately:

```text
InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.Standard=b,g,n
```

After the download, `cfgcli -g` returned the new value, and the generated
hostapd config lost `ieee80211ax=1`. Restoring `b,g,n,ax` brought it back.
This proved the package mechanism works and that it hot-applies.

## Applying to the target

The target accepted a ten-line delta:

```text
#!file_type=cfg_update_remote
InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.Standard=b,g,n,ax
...
InternetGatewayDevice.LANDevice.1.WLANConfiguration.4.Standard=b,g,n,ax
InternetGatewayDevice.LANDevice.1.WLANConfiguration.5.Standard=a,n,ac,ax
...
InternetGatewayDevice.LANDevice.1.WLANConfiguration.10.Standard=a,n,ac,ax
```

The ACS log showed `FaultCode 0`. The node rebooted after the update and
came back roughly 50 seconds later. A scan from the reference node then
showed `HE capabilities` on both bands:

```text
2.4 GHz  BSSIDs -> HT + VHT + HE
5 GHz    BSSIDs -> HT + VHT + HE
```

The change persisted across the reboot.

## Evidence

Neighboring AP view before the fix: the reference node's rows show `ax`,
the target's rows show `ac`/`n` (SSIDs and MAC addresses redacted):

![Neighboring AP view before the fix](images/wifi-statistics-before-after.png)

An iPhone connected to the target showed Wi-Fi 5 (802.11ac) before the
change (SSID and IP addresses redacted):

![iPhone Wi-Fi 5 details](images/iphone-wifi5-before.png)

The same iPhone reported Wi-Fi 6 on both nodes after the delta was
applied (SSIDs, IP addresses and router addresses redacted):

| Node | Before — Wi-Fi 5 | After — Wi-Fi 6 |
|---|---|---|
| Node A | <img src="images/iphone-wifi5-node-a.png" alt="Node A before: Wi-Fi 5" width="220"> | <img src="images/iphone-wifi6-node-a.png" alt="Node A after: Wi-Fi 6" width="220"> |
| Node B | <img src="images/iphone-wifi5-node-b.png" alt="Node B before: Wi-Fi 5" width="220"> | <img src="images/iphone-wifi6-node-b.png" alt="Node B after: Wi-Fi 6" width="220"> |

The neighboring AP view after the fix shows `ax` for every row (SSIDs
and MAC addresses redacted):

![Neighboring AP view after the fix](images/wifi-statistics-after.png)

## Why the reference node was used

The reference node had root access and the same firmware. It was used to:

- read the exact WLAN instance layout;
- test the tar format safely;
- run `iw dev ath0 scan` / `iw dev ath1 scan` to observe beacons;
- compare hostapd configs with and without `ieee80211ax=1`.

This avoids blind changes on the target and provides a rollback path.

## Protocol details

Connection Request:

```sh
curl --digest -u USER:PASS http://TARGET:7547/
```

The ACS returns `InformResponse`, then on the empty POST sends:

```xml
<cwmp:Download>
  <CommandKey>dcfg</CommandKey>
  <FileType>3 Vendor Configuration File</FileType>
  <URL>http://HOST:PORT/ax_delta.tar</URL>
  ...
</cwmp:Download>
```

The CPE fetches the file with a normal HTTP GET, then posts
`TransferComplete` with a `FaultStruct`. `FaultCode 0` is success.

## What did not work

- `SetParameterValues` on WLAN `Standard` (fault 9005).
- Tar member named `cfg_update_remote` (fault 9018).
- Assuming 802.11ax was a hardware limitation: the reference node with
  identical hardware already had it.
- Scanning from the gateway's Wi-Fi interface: `EPERM`. Scanning from the
  reference node's `ath0`/`ath1` worked.

## Caveats

- The delta targets fixed instance numbers. Confirm the band split on
  your firmware first.
- A mesh controller may re-provision nodes later. Re-apply if needed.
- Do not run `checkmesh.sh` during debugging; it reboots the node.
- The fake ACS has no authentication. Keep it on a lab LAN and stop it
  when done.
