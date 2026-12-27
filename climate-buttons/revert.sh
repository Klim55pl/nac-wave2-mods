#!/bin/sh
# Runs on the NAC as root. Restores the factory files from the backup and removes the added ones.
set -u
R="${NAC_ROOT:-}"
SRC=$(cd "$(dirname "$0")" && pwd)
QML="$R/media/datastore/ui/HMIApplications/Vehicle/ClimateHMILib/qml/ClimateHMILib"
BAK="$R/media/datastore/ui/przyciski-klimy.orig.tgz"
REMOUNT="$R/usr/bin/ovip-ssw-remount-eMMC.sh"
fail() { echo "ERROR: $*"; exit 1; }
[ -f "$BAK" ] || fail "no backup $BAK, nothing was changed"
rm -rf "$SRC/stare"; mkdir "$SRC/stare" && tar xzf "$BAK" -C "$SRC/stare" || fail "the backup did not unpack, nothing was changed"
( cd "$SRC/stare" && sha256sum -c "$SRC/oryginaly.sumy" >/dev/null 2>&1 ) || fail "wrong checksums in the backup, nothing was changed"
trap '"$REMOUNT" RWRO >/dev/null 2>&1' EXIT
"$REMOUNT" RORW
for f in $(awk '{print $2}' "$SRC/oryginaly.sumy"); do
    cp "$SRC/stare/$f" "$QML/$f.nowy" && chmod 644 "$QML/$f.nowy" && mv -f "$QML/$f.nowy" "$QML/$f" || fail "restoring stopped at $f, run it again"
done
rm -f "$QML/KlimaPasek.qml" "$QML/KlimaOdbiornik.qml" "$QML/KlimaWspolne.js" "$QML/KlimaPliki.js" "$QML"/*.nowy
sync
( cd "$QML" && sha256sum -c "$SRC/oryginaly.sumy" >/dev/null 2>&1 ) || fail "wrong checksums after restoring, run it again"
echo "DONE: factory files restored, checksums match."
echo "Now: ignition OFF, wait until the NAC and ESP LEDs go out, ignition ON. Never use 'reboot'."
