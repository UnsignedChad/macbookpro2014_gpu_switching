# Dual-GPU on the MacBook Pro 11,3 (Intel iGPU + NVIDIA) under Linux

Apple's firmware **hides the Intel Iris Pro iGPU** whenever the booted OS isn't macOS, so a stock
Linux install on a MacBookPro11,3 sees only the NVIDIA GT 750M. This un-hides the iGPU, gives you a
clean **reboot-to-switch** between Intel and NVIDIA, **live per-app offload** to the NVIDIA, and a
panel button that shows/controls it all. Built + verified on Debian 13 (kernel 6.12), XFCE/X11.

## The honest constraint (read this first)

macOS-style **hot** switching of the whole desktop is **not possible** on Linux here. macOS keeps
both GPUs powered and flips the gmux mux inside a vblank (a closed-driver handover); Linux has no
cross-driver (`i915`↔`nouveau`) vblank sync and no live desktop-GPU migration, and `vga_switcheroo`
runtime switching black-screens on retina models. So:

- **Whole desktop on Intel _or_ NVIDIA** → chosen at boot, change = **reboot**.
- **A specific game/app on the other GPU** → **live, no reboot** via `DRI_PRIME=1`.

## How the iGPU gets un-hidden

`apple_set_os.efi` (0xbb, ~60 lines — `efi/apple_set_os.c`, audited) calls the Apple "Set OS"
EFI protocol with vendor `"Apple Inc."`, so the firmware stops hiding the iGPU for that boot. It
must run every boot. **GRUB chainloading it fails** on this Mac (`error: image not loaded` — Apple's
EFI rejects GRUB's `LoadImage`, even with Secure Boot off). The fix that works: register it as a
**firmware boot entry placed first in `BootOrder`** — the Apple firmware loads it, it returns, and
the firmware **falls through to the next entry** (`debian`), now with the iGPU visible. The gmux then
routes the internal panel per the `gpu-power-prefs` EFI NVRAM variable.

## Install

```sh
sudo ./setup.sh          # un-hides iGPU, installs tools, defaults to Intel
# then add the panel widget (XFCE Generic Monitor -> /usr/local/bin/gpu-perf-genmon) — see setup output
sudo reboot
```
Requirements: EFI boot, **Secure Boot off** (these Macs have none), `/boot/efi` mounted, `efibootmgr`,
XFCE/X11. `setup.sh` auto-detects the ESP.

## Daily use

| Want | Do |
|---|---|
| See which GPU is driving the desktop | the **panel button** (`Intel` blue / `NVIDIA` green / `NVIDIA MAX` orange) |
| Run a game/emulator on the NVIDIA now | `DRI_PRIME=1 <game>` (live; boost the NVIDIA first) |
| Boost the NVIDIA for those games | panel menu → "boost", or `sudo gpu-perf on` |
| Move the **whole** desktop to NVIDIA | panel menu → "Switch…", or `sudo gpu-mode nvidia` + reboot |
| Back to Intel (battery) | `sudo gpu-mode intel` + reboot |

External HDMI/Thunderbolt outputs are wired **only to the NVIDIA** — for external monitors, switch
the desktop to NVIDIA.

## Tools (`bin/` → `/usr/local/bin/`)

- **`gpu-active`** — prints `intel`|`nvidia` (which GPU drives the panel); no sudo, index-independent.
- **`gpu-mode`** `intel|nvidia|status` — sets the boot GPU (`gpu-power-prefs` NVRAM) + records the
  choice (`/var/lib/gpu-mode.pref`, because the var can't be *read back* on Apple firmware). Reboot to apply.
- **`gpu-perf`** `on|off|toggle|status` — NVIDIA (nouveau) reclock, pstate `0f` max / `07` save;
  finds the pstate by PCI address so it survives card renumbering.
- **`gpu-perf-genmon`** / **`gpu-perf-click`** — the XFCE panel widget + its click menu.

## Recovery

If a boot ever comes up **black** (the panel was routed to Intel but `apple_set_os` didn't run):
**NVRAM reset — hold Cmd+Opt+P+R through ~2 chimes.** That clears `gpu-power-prefs` (→ NVIDIA) and
the `apple_set_os` boot entry; Debian still boots on NVIDIA. Re-run `setup.sh` to restore it.

To remove everything: delete `/usr/local/bin/gpu-{active,mode,perf,perf-genmon,perf-click}`,
`/etc/sudoers.d/gpu-{perf,switch}`, the `apple_set_os` boot entry (`efibootmgr -b NNNN -B`), and
`/boot/efi/EFI/custom/apple_set_os.efi`.

## Files

```
setup.sh                 one-shot installer (auto-detects the ESP)
bin/                     the five GPU tools
sudoers/                 passwordless rules for the panel (templated user)
efi/apple_set_os.efi     the EFI shim that un-hides the iGPU (+ audited .c source)
panel/genmon-gpu.rc      reference XFCE Generic-Monitor config
```

Research code for a specific machine (MacBookPro11,3, broadcom-free). Offsets/wiring are model-specific.
