#!/bin/sh
# Scan beacons from a rooted node and show HT/VHT/HE capabilities.
#
# Usage:
#   sh verify_wifi6.sh ath0 ath1
#
# Optional first argument prefix to filter BSSIDs:
#   BSSID_PREFIX=aa:bb:cc sh verify_wifi6.sh ath0
#
# Run this on a reference node (root), not on the node being changed.
set -u

BSSID_PREFIX="${BSSID_PREFIX:-}"

if [ "$#" -eq 0 ]; then
    echo "usage: $0 <2.4GHz-iface> [5GHz-iface]"
    echo "example: $0 ath0 ath1"
    exit 1
fi

for dev in "$@"; do
    echo "===== $dev ====="
    iw dev "$dev" scan 2>/dev/null | awk -v prefix="$BSSID_PREFIX" '
        /^BSS /{
            mac=$2
            if (prefix == "") {
                show=1
            } else {
                show=(index(mac, prefix) == 1)
            }
        }
        show && (/^BSS / ||
                 /SSID:/ ||
                 /freq:/ ||
                 /HT capabilities/ ||
                 /VHT capabilities/ ||
                 /HE capabilities/) {print}
    '
done
