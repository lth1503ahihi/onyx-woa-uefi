#!/system/bin/sh
set -eu
MODE="${1:-ro}"
case "$MODE" in
    ro) READONLY=1 ;;
    rw) READONLY=0 ;;
    *) echo "Expected ro or rw"; exit 1 ;;
esac
G1=/config/usb_gadget/g1
G2=/config/usb_gadget/onyx_win
test "$(readlink -f /dev/block/by-name/win)" = /dev/block/sda36
if grep -q '/dev/block/sda36 ' /proc/mounts; then
    echo "STOP: win mounted"
    exit 1
fi
test "$(blockdev --getss /dev/block/sda36)" = 4096
test ! -d "$G2"
cat "$G1/UDC" > /tmp/onyx_ums_controller
test -s /tmp/onyx_ums_controller
mkdir "$G2"
echo 0x18d1 > "$G2/idVendor"
echo 0x4ee0 > "$G2/idProduct"
echo 0x0200 > "$G2/bcdUSB"
echo 0x0100 > "$G2/bcdDevice"
mkdir "$G2/strings/0x409"
echo e623e3d4-win > "$G2/strings/0x409/serialnumber"
echo Onyx > "$G2/strings/0x409/manufacturer"
echo Onyx-Windows-Disk > "$G2/strings/0x409/product"
mkdir "$G2/configs/c.1"
echo 250 > "$G2/configs/c.1/MaxPower"
mkdir "$G2/configs/c.1/strings/0x409"
echo "win-$MODE" > "$G2/configs/c.1/strings/0x409/configuration"
mkdir "$G2/functions/mass_storage.win"
L="$G2/functions/mass_storage.win/lun.0"
echo "$READONLY" > "$L/ro"
echo 0 > "$L/cdrom"
echo 1 > "$L/removable"
echo /dev/block/sda36 > "$L/file"
ln -s "$G2/functions/mass_storage.win" "$G2/configs/c.1/f1"
trap 'echo "BIND FAILED"; cat /tmp/onyx_ums_controller > "$G1/UDC"; setprop sys.usb.config mtp,adb' 1 2 3 15
setprop sys.usb.config onyx_ums_only
echo none > "$G1/UDC"
if ! cat /tmp/onyx_ums_controller > "$G2/UDC"; then
    echo "Cannot bind standalone UMS, restoring original gadget"
    cat /tmp/onyx_ums_controller > "$G1/UDC"
    setprop sys.usb.config mtp,adb
    exit 1
fi
echo "UMS_BOUND_$MODE"
cat "$G2/UDC"
cat "$L/ro"
cat "$L/file"
