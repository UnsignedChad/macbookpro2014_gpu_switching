#!/bin/bash
# Dual-GPU setup for the MacBook Pro 11,x (Intel iGPU + NVIDIA) on Debian/XFCE.
# Un-hides the Intel iGPU, installs the GPU tools + panel control, and defaults the
# desktop to Intel (battery). Run as root on the target machine.
# Requirements: EFI boot, Secure Boot OFF, /boot/efi mounted, efibootmgr, an XFCE/X11
# desktop. Run once; reboot afterward.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
[ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }
[ -d /sys/firmware/efi ] || { echo "Not booted in EFI mode."; exit 1; }
USER_NAME="${SUDO_USER:-$(logname 2>/dev/null || true)}"
[ -n "$USER_NAME" ] || { echo "Set USER_NAME=<your-login> and rerun."; exit 1; }
echo "Target user: $USER_NAME"

echo "== 1/5  GPU tools -> /usr/local/bin =="
install -m755 "$HERE"/bin/* /usr/local/bin/

echo "== 2/5  passwordless sudo for the panel (switch + boost) =="
for s in gpu-perf gpu-switch; do
  sed "s/__USER__/$USER_NAME/" "$HERE/sudoers/$s" > "/etc/sudoers.d/$s"
  chmod 440 "/etc/sudoers.d/$s"
  visudo -cf "/etc/sudoers.d/$s" >/dev/null || { echo "bad sudoers: $s"; rm -f "/etc/sudoers.d/$s"; exit 1; }
done

echo "== 3/5  un-hide the Intel iGPU via apple_set_os.efi (firmware boot entry) =="
mkdir -p /boot/efi/EFI/custom
install -m700 "$HERE/efi/apple_set_os.efi" /boot/efi/EFI/custom/apple_set_os.efi
ESP_SRC=$(findmnt -n -o SOURCE /boot/efi)
ESP_DISK="/dev/$(lsblk -no PKNAME "$ESP_SRC")"
ESP_PART=$(cat "/sys/class/block/$(basename "$ESP_SRC")/partition")
echo "   ESP: $ESP_SRC  (disk $ESP_DISK, partition $ESP_PART)"
for n in $(efibootmgr | grep -i apple_set_os | grep -oE 'Boot[0-9A-Fa-f]{4}' | sed s/Boot//); do
  efibootmgr -b "$n" -B >/dev/null 2>&1 || true
done
efibootmgr -c -d "$ESP_DISK" -p "$ESP_PART" -L apple_set_os -l '\EFI\custom\apple_set_os.efi' >/dev/null
NEW=$(efibootmgr | grep -i apple_set_os | grep -oE 'Boot[0-9A-Fa-f]{4}' | head -1 | sed s/Boot//)
REST=$(efibootmgr | sed -n 's/^BootOrder: //p' | tr ',' '\n' | grep -v "^$NEW$" | paste -sd,)
efibootmgr -o "$NEW,$REST" >/dev/null
echo "   BootOrder: $(efibootmgr | sed -n 's/^BootOrder: //p')  (apple_set_os first)"

echo "== 4/5  default the desktop to the Intel iGPU (battery) =="
/usr/local/bin/gpu-mode intel

echo "== 5/5  panel widget (manual, XFCE) =="
cat <<'NOTE'
   Add the GPU button to your panel:
     1) sudo apt install xfce4-genmon-plugin   (if not present)
     2) Right-click panel -> Panel -> Add New Items -> "Generic Monitor"
     3) Right-click the new item -> Properties:
          Command = /usr/local/bin/gpu-perf-genmon
          Period  = 3  (seconds);  uncheck "Label"
   It then shows Intel/NVIDIA and a click opens the switch/boost menu.
   (Reference config: panel/genmon-gpu.rc)
NOTE
echo
echo "DONE.  Reboot to bring the desktop up on Intel."
