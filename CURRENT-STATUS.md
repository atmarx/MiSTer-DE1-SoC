# Current Status — updated 2026-11-27

## What Works

- Board boots fully: U-Boot → kernel → MiSTer binary (v200202)
- FPGA programs successfully with DE1-SoC menu.rbf ("Identified 8BIT core")
- MiSTer.ini parsed correctly (4,245 bytes, all settings applied)
- VGA output: 640x480@60 with `forced_scandoubler=1`
- Menu displays 4 cores: Atari2600, C64, Genesis, SNES
- USB keyboard detected and working (Apple Extended USB Keyboard)
- OSD accessible via F12 — ROM loading works
- **SNES core runs games** (Mario Collection 3 confirmed)
- **Genesis core runs games** (Sonic the Hedgehog confirmed)
- **C64 core works** (BASIC prompt, keyboard input)
- USB gamepad working (ZhiXu Gamepad 0079:181c, mapped via OSD)
- SSH access over ethernet (root@10.10.1.130, key auth working)
- DIP switches confirmed: SW10 zig-zag (ON OFF ON OFF ON OFF)

## Bring-up Notes (resolved)

### INI Parser Bug — RESOLVED

**Root cause:** Unknown.  The original write-up blamed an 8.3 short-name collision between `MiSTer` and `MiSTer.ini` — that's wrong.  Their short names are `MISTER` (blank extension) and `MISTER.INI`, two distinct directory entries, and the kernel's vfat driver opens an exact path, not a first-found prefix match.  (The old note also said "exfat" while the card is FAT32 — another tell it was a story fitted to the result.)  The symptom went away on the reflash that moved `MiSTer.ini` ahead of `MiSTer`, so order may genuinely matter — but if it does, the mechanism is userspace, not the kernel: on a fresh FAT32 card `readdir()` returns entries in creation order, and any code in the MiSTer binary that scans the root and takes the first loose match (e.g. alt-INI discovery) would be order-sensitive.  Unverified.  Bench test: flash with `MiSTer` copied first and compare the `INI_PARSER ... size N` serial line against 4245.

**What we know works:** a fresh flash via `flash-sd.sh` (which copies `MiSTer.ini` before `MiSTer` — keep it that way until the bench test says otherwise).  Serial output after:

```
INI_PARSER : Opened file MiSTer.ini with size 4245 bytes.
```

### VGA 240p / "input timing not supported" — RESOLVED

**Root cause:** Menu core outputs native 240p (529x240 @ 15.7kHz). Most VGA monitors need 31kHz+ horizontal sync.

**Fix:** Set `forced_scandoubler=1` in MiSTer.ini. This doubles the scan rate to ~31kHz (480p), which standard VGA monitors can display.

### SSH key auth — RESOLVED

**Root cause:** `ssh-copy-id` created `/root/.ssh/` with mode 775.  OpenSSH refuses `authorized_keys` when the directory is group-writable.

**Fix:** `flash-sd.sh` now mounts `linux.img` after copying and injects keys with correct permissions (`.ssh` 700, `authorized_keys` 600).  Put your public key at `extras/authorized_keys` before flashing:

```bash
cp ~/.ssh/id_ed25519.pub extras/authorized_keys
```

## Configuration

### MiSTer.ini (key settings)

```ini
forced_scandoubler=1   ; REQUIRED for VGA monitors (doubles 240p to 480p)
vga_scaler=0           ; must be 0 (no HDMI scaler on DE1-SoC)
video_mode=6           ; 640x480@60 — universal VGA support
video_info=10          ; show video info on boot (debugging)
```

### Network

- IP: 10.10.1.130 (DHCP from home network)
- SSH: `ssh root@10.10.1.130` (key auth, or password `1`)
- Services running: sshd, connman, ntpd, ProFTPD

## Known Issues

### Background static/noise on VGA

The menu screen has visible static behind the core list. May be related to:
- SW0-SW9 positions (currently all ON, try all OFF)
- ADV7123 VGA DAC signal quality (hardware characteristic)
- No background image loaded (no `menu.png` on card)

Goes away once a core loads.

## Next Up

- **ao486**: core, BIOS, empty 512 MB VHD, and FreeDOS floppy are staged — needs a DOS install session at the bench
- **OLED status display**: `extras/oled-status.sh` written, wiring documented in README, not yet tested on hardware
- **INI copy-order bench test**: see the INI parser note above

## Serial Console

UART is via FTDI USB on xmuse (`/dev/ttyUSB0`, 115200 baud). User `xram` needs sudo for access (not in `dialout` group).

```bash
sudo stty -F /dev/ttyUSB0 115200 cs8 -parenb -cstopb raw -echo
sudo cat /dev/ttyUSB0
```

## ROMs on Card

```
/games/Atari2600/Asteroids.a26
/games/Atari2600/Pac-Man.a26
/games/Atari2600/Pitfall.a26
/games/Atari2600/SpaceInvaders.a26
/games/Genesis/Sonic.rom
/games/SNES/MarioCollection3.smc
```

Use simple filenames — no spaces, parentheses, or special characters.
