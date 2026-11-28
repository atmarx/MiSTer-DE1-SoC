# MiSTer FPGA on Terasic DE1-SoC

Retro gaming platform using the [MiSTer](https://mister-devel.github.io/MkDocs_MiSTer/) FPGA project on a **Terasic DE1-SoC** board. This is NOT the standard DE10-Nano that MiSTer targets — the DE1-SoC has a different FPGA chip and requires its own builds of every core.

Got a DE1-SoC collecting dust? This repo has everything needed to turn it into a retro gaming console — just add the binary files and ROMs.

## Hardware

| | DE1-SoC (this board) | DE10-Nano (standard MiSTer) |
|---|---|---|
| **FPGA** | Cyclone V 5CSEMA5F31C6 | Cyclone V 5CSEBA6U23I7 |
| **Video** | VGA DAC (ADV7123) only | HDMI |
| **Power** | 12V barrel jack | 5V USB |
| **RAM** | 1 GiB DDR3 | 1 GiB DDR3 |
| **.rbf files** | NOT interchangeable | Standard MiSTer builds |

The FPGA chips are different — `.rbf` bitstream files compiled for DE10-Nano will not work. You must use DE1-SoC-specific builds from the [MiSTer-DE1-SoC](https://github.com/MiSTer-DE1-SoC) GitHub organization.

### Connections

- **VGA**: DB-15 connector → VGA monitor (no HDMI on this board)
- **USB**: USB-A ports for keyboard, controllers, storage
- **Ethernet**: RJ-45 HPS Ethernet (DHCP, SSH enabled, root/no password)
- **UART**: Mini-USB serial console (115200 baud) for boot debugging
- **Power**: 12V DC barrel jack

### The FPGA runs hot — consider adding a heatsink.

## Quick Start

### 1. Download Binary Files

This repo contains scripts and configuration only. You need to download the binary files from the [MiSTer-DE1-SoC](https://github.com/MiSTer-DE1-SoC) organization:

| File | Source Repo | Place In |
|------|------------|----------|
| `MiSTer` (binary) | [Main_MiSTer](https://github.com/MiSTer-DE1-SoC/Main_MiSTer) → `releases/` | `boot/` |
| `menu.rbf` | [Menu_MiSTer](https://github.com/MiSTer-DE1-SoC/Menu_MiSTer) → `releases/` | `boot/` |
| `zImage_dtb` | [Linux-Kernel](https://github.com/MiSTer-DE1-SoC/Linux-Kernel) → `releases/` | `linux/` |
| `linux.img` | [Linux-Kernel](https://github.com/MiSTer-DE1-SoC/Linux-Kernel) → `releases/` | `linux/` |
| `uboot.img` | [u-boot_MiSTer](https://github.com/MiSTer-DE1-SoC/u-boot_MiSTer) → `releases/` | `linux/` |

Core `.rbf` files go in `cores/` — download from individual core repos (e.g., [SNES_MiSTer](https://github.com/MiSTer-DE1-SoC/SNES_MiSTer), [Genesis_MiSTer](https://github.com/MiSTer-DE1-SoC/Genesis_MiSTer)).

**Important**: Each repo has a `releases/` *directory* in the source tree — not a GitHub Releases page. Look for the `.rbf` or binary file inside that directory.

### 2. Flash an SD Card

```bash
sudo ./flash-sd.sh /dev/mmcblk0    # or /dev/sdX for USB readers
```

The script handles everything: wipe, partition, format, bootloader, copy files. Any 2GB+ microSD card works.

### 3. Boot

1. Insert card into the DE1-SoC's microSD slot
2. Set **SW10** to zig-zag: **ON OFF ON OFF ON OFF**
3. Connect VGA monitor
4. Connect USB keyboard
5. Power on

You should see the MiSTer menu with available cores listed.

## DIP Switches (CRITICAL)

**SW10** must be set to the zig-zag pattern for the HPS to program the FPGA:

```
SW10:  1   2   3   4   5   6
       ON  OFF ON  OFF ON  OFF
```

This sets MSEL[4:0] for FPPx32 configuration mode. Getting this wrong causes: `"GPI[31]==1. FPGA is uninitialized or incompatible core loaded."`

Other switches:
- **SW0-SW9** (front slide switches): All ON
- **SW16**: Unpopulated (screenprinted pads only)

## SD Card Layout

Two partitions in "natural order" (per MiSTer README):

| Partition | Type | Start | Contents |
|-----------|------|-------|----------|
| p1 | FAT32 (0x0c) | Sector 4096 | All MiSTer files |
| p2 | Altera boot (0xa2) | Sector 2048 | U-Boot SPL (1 MB) |

**Why this order matters:**
- U-Boot hardcodes partition 1 for loading files — FAT32 **must** be p1
- The Cyclone V BootROM scans all partitions for type 0xa2, so its slot doesn't matter

### FAT32 Contents

```
/MiSTer              # Main binary (DE1-SoC build)
/MiSTer.ini          # Configuration (VGA-specific settings)
/menu.rbf            # Menu core (DE1-SoC build)
/*.rbf               # Game system cores
/linux/zImage_dtb    # Linux kernel + device tree
/linux/linux.img     # Root filesystem (loop-mounted at boot)
/config/             # Created at runtime by MiSTer
/games/              # ROM files organized by system
```

## Boot Sequence

1. **BootROM**: Cyclone V reads partition table, finds type 0xa2, loads U-Boot SPL
2. **U-Boot SPL**: Loads full U-Boot from the same partition
3. **U-Boot**: Reads FAT32 (p1) — loads `menu.rbf` (programs FPGA), loads `zImage_dtb`
4. **Linux**: Kernel boots, loop-mounts `/linux/linux.img` as rootfs
5. **MiSTer**: Binary launches via `inittab`, reads `MiSTer.ini`, configures video, scans for cores

The FAT32 partition is mounted at `/media/fat/` inside the MiSTer Linux environment.

## VGA Configuration (MiSTer.ini)

The DE1-SoC has a VGA DAC — not HDMI. Key settings in `MiSTer.ini`:

```ini
vga_scaler=0           ; DE1-SoC has no HDMI scaler — must be 0
forced_scandoubler=1   ; REQUIRED — doubles 240p to 480p for VGA monitors
video_mode=6           ; 640x480@60 — safest for VGA monitors
video_info=10          ; Show video info for 10 sec on boot (debugging)
```

### Video Modes

| Mode | Resolution | Notes |
|------|-----------|-------|
| 0 | 1280x720@60 | Default — may not work on all VGA monitors |
| 5 | 800x600@60 | Good compatibility |
| **6** | **640x480@60** | **Recommended — universal VGA support** |
| 1 | 1024x768@60 | If your monitor supports it |

**Do not set `vga_scaler=1`** — this routes video through HDMI scaler hardware which doesn't exist on the DE1-SoC, resulting in no output.

## Available Cores

The [MiSTer-DE1-SoC](https://github.com/MiSTer-DE1-SoC) GitHub organization has 39 repos. Tested and confirmed working:

| Core | Status | Notes |
|------|--------|-------|
| SNES | Working | Games load and play |
| Sega Genesis | Working | Games load and play |
| Commodore 64 | Working | BASIC prompt, keyboard input, .d64 loading |
| Atari 2600 | Working | ROM loading via OSD |
| ao486 (DOS PC) | Staged | Core + BIOS downloaded, needs DOS install |

Additional available (untested): NeoGeo, Minimig-AGA (Amiga), Gameboy, Game Gear, TurboGrafx-16, ZX Spectrum, Apple I, Archimedes, and more.

To add a core: download the `.rbf` from the repo's `releases/` directory and place it in `cores/`. The flash script copies all `.rbf` files from `cores/` to the SD card root.

**Important**: Only use `.rbf` files from the DE1-SoC org. Standard MiSTer cores from `MiSTer-devel` are built for the DE10-Nano FPGA and will not work.

## ao486 (DOS PC) Setup

The ao486 core turns the DE1-SoC into a 486 PC running DOS. Setup requires a few extra files beyond the `.rbf` core:

```
cores/ao486/
├── ao486_*.rbf         # Core bitstream
├── bios/
│   ├── boot0.rom       # Primary BIOS
│   └── boot1.rom       # Secondary BIOS
├── DOS.vhd             # 512MB virtual hard disk (empty, for DOS install)
└── floppy/
    ├── FLOPPY.img       # FreeDOS boot floppy
    └── README.md
```

The flash script copies these to `games/ao486/` on the SD card, plus any game files from `cores/ao486/games/` into a `shared/` directory for transfer into the VHD from DOS.

BIOS ROMs are from the [ao486_MiSTer](https://github.com/MiSTer-DE1-SoC/ao486_MiSTer) repo. Create an empty VHD with:

```bash
dd if=/dev/zero of=cores/ao486/DOS.vhd bs=1M count=512
```

## Input Devices

MiSTer supports USB HID devices:
- **USB keyboards**: Work immediately for menu navigation and games
- **USB gamepads**: Map buttons via the OSD (F12) — tested with generic USB controllers
- **Bluetooth**: Supported with a USB BT dongle — MiSTer enters pairing mode when no controller is detected

Multiple controllers work simultaneously for multiplayer.

## SSH Access

MiSTer's Linux has sshd enabled by default:

```bash
ssh root@<ip>           # No password, or password "1"
```

Check your DHCP server/router for the assigned IP. You can also find it via serial console or by scanning `nmap -sn <your-subnet>`.

**SSH key injection**: Place your public key at `extras/authorized_keys` before flashing — the script will inject it into `linux.img` with correct permissions. No manual chmod needed.

## Serial Console (Debugging)

Connect USB to the DE1-SoC's mini-USB UART port (FTDI FT232R):

```bash
screen /dev/ttyUSB0 115200
```

Serial output shows the full boot process — invaluable for debugging video/boot issues.

## Troubleshooting

### "FPGA is uninitialized or incompatible core loaded"

Wrong DIP switches or wrong `menu.rbf`.
- Verify SW10: ON OFF ON OFF ON OFF
- Verify `menu.rbf` is the DE1-SoC build, not DE10-Nano

### No VGA output / black screen

- Check `vga_scaler=0` in MiSTer.ini
- Try `video_mode=6` (640x480)
- Make sure `forced_scandoubler=1` is set

### Static / garbled VGA output

The menu core outputs native 240p (529x240 @ 15.7kHz) if `forced_scandoubler` isn't set. Standard VGA monitors need 31kHz+ horizontal sync.

### MiSTer.ini settings ignored

Seen once during bring-up; a clean reflash with `flash-sd.sh` fixed it.  Root cause never pinned down.  (An earlier version of this README blamed an 8.3 FAT name collision between `MiSTer` and `MiSTer.ini` — that was wrong; their short names are `MISTER` and `MISTER.INI`, which don't collide.)

Check serial output for `INI_PARSER : Opened file MiSTer.ini with size N bytes.` — `N` should match the file on the card.  If not, reflash.

### Kernel panic on boot

- Verify `linux.img` exists at `/linux/linux.img` on the FAT32 partition
- Verify FAT32 is partition 1

### U-Boot "bad CRC, using default environment"

Normal — U-Boot has no saved environment, uses compiled defaults. Does not affect boot.

## Extras

### OLED Status Display (SSD1306)

`extras/oled-status.sh` drives a 128x64 I2C OLED display connected to the DE1-SoC's **LTC CON** header. It cycles through status pages showing current core, system stats, available cores, and network info.

Wiring (LTC CON header, 2mm pitch):

| LTC Pin | Signal | OLED Wire |
|---------|--------|-----------|
| Pin 2 | 3.3V | VCC |
| Pin 3 | GND | GND |
| Pin 9 | HPS I2C2 SDA | SDA |
| Pin 11 | HPS I2C2 SCL | SCL |

Requires 2mm pitch jumper wires. No software dependencies — uses `i2cset` from i2c-tools (included in MiSTer's Linux).

## Future Ideas

- **Bluetooth controllers**: USB BT dongle for wireless gamepads (MiSTer has built-in pairing support)
- **ao486 DOS gaming**: Doom, Wolfenstein 3D, and other DOS classics on FPGA hardware
- **More cores**: NeoGeo, Amiga, TurboGrafx-16, and 30+ other systems available
- **OLED status display**: Tiny I2C display showing current core, IP, system stats (script included)
- **Button-controlled display**: Wire pushbuttons to HPS GPIO pins on LTC header for page cycling

## File Sizes (for verification)

```
550,056    boot/MiSTer        (DE1-SoC binary v200202)
  4,245    boot/MiSTer.ini    (VGA config)
2,367,348  boot/menu.rbf      (DE1-SoC menu core 20191221)
8,821,023  linux/zImage_dtb   (kernel + device tree)
328,204,288 linux/linux.img   (root filesystem)
  519,680  linux/uboot.img    (U-Boot bootloader)
```

## Sources

- **DE1-SoC port**: https://github.com/MiSTer-DE1-SoC (39 repos, last updated ~2020)
- **Main MiSTer project**: https://github.com/MiSTer-devel (DE10-Nano only)
- **MiSTer wiki**: https://mister-devel.github.io/MkDocs_MiSTer/

The DE1-SoC port is community-maintained and appears inactive since early 2020. The cores and binary are functional but frozen at their last release versions.

## License

The scripts and configuration in this repo are [Apache 2.0](LICENSE). The [NOTICE](NOTICE) file is required to be preserved in any redistribution — read it. FPGA cores, MiSTer binary, Linux images, and game ROMs have their own licenses — see their respective source repositories.
