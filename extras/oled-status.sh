#!/bin/bash
# MiSTer DE1-SoC OLED Status Display (SSD1306 128x64 via I2C)
#
# Wiring (DE1-SoC JP1 GPIO header):
#   OLED VCC → JP1 3.3V (pin 29)
#   OLED GND → JP1 GND  (pin 30)
#   OLED SCL → JP1 GPIO2013 (i2c-gpio SCL)
#   OLED SDA → JP1 GPIO2012 (i2c-gpio SDA)
#
# The i2c-gpio driver is already loaded on MiSTer's kernel,
# using /dev/i2c-1 with GPIO lines 2012 (SDA) and 2013 (SCL).
#
# Usage: ./oled-status.sh [bus] [addr]
#   bus:  I2C bus number (default: 1)
#   addr: SSD1306 I2C address (default: 0x3c)
#
# Cycles through status pages. Press Ctrl-C to stop.

I2C_BUS="${1:-1}"
I2C_ADDR="${2:-0x3c}"
PAGE_INTERVAL=5  # seconds per page

# --- SSD1306 Constants ---
CMD=0x00    # Co=0, D/C#=0 (command)
DATA=0x40   # Co=0, D/C#=1 (data)

# --- 5x7 Font (ASCII 32-127, stored as 5 bytes per char) ---
# Minimal font - each character is 5 columns of 8 pixels
declare -a FONT
# Space through /
FONT[32]="00 00 00 00 00"  # space
FONT[33]="00 00 5f 00 00"  # !
FONT[34]="00 07 00 07 00"  # "
FONT[35]="14 7f 14 7f 14"  # #
FONT[36]="24 2a 7f 2a 12"  # $
FONT[37]="23 13 08 64 62"  # %
FONT[38]="36 49 55 22 50"  # &
FONT[39]="00 05 03 00 00"  # '
FONT[40]="00 1c 22 41 00"  # (
FONT[41]="00 41 22 1c 00"  # )
FONT[42]="14 08 3e 08 14"  # *
FONT[43]="08 08 3e 08 08"  # +
FONT[44]="00 50 30 00 00"  # ,
FONT[45]="08 08 08 08 08"  # -
FONT[46]="00 60 60 00 00"  # .
FONT[47]="20 10 08 04 02"  # /
# 0-9
FONT[48]="3e 51 49 45 3e"  # 0
FONT[49]="00 42 7f 40 00"  # 1
FONT[50]="42 61 51 49 46"  # 2
FONT[51]="21 41 45 4b 31"  # 3
FONT[52]="18 14 12 7f 10"  # 4
FONT[53]="27 45 45 45 39"  # 5
FONT[54]="3c 4a 49 49 30"  # 6
FONT[55]="01 71 09 05 03"  # 7
FONT[56]="36 49 49 49 36"  # 8
FONT[57]="06 49 49 29 1e"  # 9
# : through @
FONT[58]="00 36 36 00 00"  # :
FONT[59]="00 56 36 00 00"  # ;
FONT[60]="08 14 22 41 00"  # <
FONT[61]="14 14 14 14 14"  # =
FONT[62]="00 41 22 14 08"  # >
FONT[63]="02 01 51 09 06"  # ?
FONT[64]="32 49 79 41 3e"  # @
# A-Z
FONT[65]="7e 11 11 11 7e"  # A
FONT[66]="7f 49 49 49 36"  # B
FONT[67]="3e 41 41 41 22"  # C
FONT[68]="7f 41 41 22 1c"  # D
FONT[69]="7f 49 49 49 41"  # E
FONT[70]="7f 09 09 09 01"  # F
FONT[71]="3e 41 49 49 7a"  # G
FONT[72]="7f 08 08 08 7f"  # H
FONT[73]="00 41 7f 41 00"  # I
FONT[74]="20 40 41 3f 01"  # J
FONT[75]="7f 08 14 22 41"  # K
FONT[76]="7f 40 40 40 40"  # L
FONT[77]="7f 02 0c 02 7f"  # M
FONT[78]="7f 04 08 10 7f"  # N
FONT[79]="3e 41 41 41 3e"  # O
FONT[80]="7f 09 09 09 06"  # P
FONT[81]="3e 41 51 21 5e"  # Q
FONT[82]="7f 09 19 29 46"  # R
FONT[83]="46 49 49 49 31"  # S
FONT[84]="01 01 7f 01 01"  # T
FONT[85]="3f 40 40 40 3f"  # U
FONT[86]="1f 20 40 20 1f"  # V
FONT[87]="3f 40 38 40 3f"  # W
FONT[88]="63 14 08 14 63"  # X
FONT[89]="07 08 70 08 07"  # Y
FONT[90]="61 51 49 45 43"  # Z
# [ through `
FONT[91]="00 7f 41 41 00"  # [
FONT[92]="02 04 08 10 20"  # backslash
FONT[93]="00 41 41 7f 00"  # ]
FONT[94]="04 02 01 02 04"  # ^
FONT[95]="40 40 40 40 40"  # _
FONT[96]="00 01 02 04 00"  # `
# a-z
FONT[97]="20 54 54 54 78"  # a
FONT[98]="7f 48 44 44 38"  # b
FONT[99]="38 44 44 44 20"  # c
FONT[100]="38 44 44 48 7f" # d
FONT[101]="38 54 54 54 18" # e
FONT[102]="08 7e 09 01 02" # f
FONT[103]="0c 52 52 52 3e" # g
FONT[104]="7f 08 04 04 78" # h
FONT[105]="00 44 7d 40 00" # i
FONT[106]="20 40 44 3d 00" # j
FONT[107]="7f 10 28 44 00" # k
FONT[108]="00 41 7f 40 00" # l
FONT[109]="7c 04 18 04 78" # m
FONT[110]="7c 08 04 04 78" # n
FONT[111]="38 44 44 44 38" # o
FONT[112]="7c 14 14 14 08" # p
FONT[113]="08 14 14 18 7c" # q
FONT[114]="7c 08 04 04 08" # r
FONT[115]="48 54 54 54 20" # s
FONT[116]="04 3f 44 40 20" # t
FONT[117]="3c 40 40 20 7c" # u
FONT[118]="1c 20 40 20 1c" # v
FONT[119]="3c 40 30 40 3c" # w
FONT[120]="44 28 10 28 44" # x
FONT[121]="0c 50 50 50 3c" # y
FONT[122]="44 64 54 4c 44" # z

# --- I2C helpers ---
ssd_cmd() {
    i2cset -y "$I2C_BUS" "$I2C_ADDR" "$CMD" "$1" b 2>/dev/null
}

ssd_data() {
    i2cset -y "$I2C_BUS" "$I2C_ADDR" "$DATA" "$1" b 2>/dev/null
}

# --- SSD1306 Init ---
ssd1306_init() {
    ssd_cmd 0xAE  # display off
    ssd_cmd 0xD5  # set clock div
    ssd_cmd 0x80
    ssd_cmd 0xA8  # set multiplex
    ssd_cmd 0x3F  # 64 rows
    ssd_cmd 0xD3  # set display offset
    ssd_cmd 0x00
    ssd_cmd 0x40  # set start line 0
    ssd_cmd 0x8D  # charge pump
    ssd_cmd 0x14  # enable
    ssd_cmd 0x20  # memory mode
    ssd_cmd 0x00  # horizontal addressing
    ssd_cmd 0xA1  # seg remap
    ssd_cmd 0xC8  # com scan dec
    ssd_cmd 0xDA  # set com pins
    ssd_cmd 0x12
    ssd_cmd 0x81  # set contrast
    ssd_cmd 0xCF
    ssd_cmd 0xD9  # set precharge
    ssd_cmd 0xF1
    ssd_cmd 0xDB  # set vcomh deselect
    ssd_cmd 0x40
    ssd_cmd 0xA4  # display from RAM
    ssd_cmd 0xA6  # normal (not inverted)
    ssd_cmd 0xAF  # display on
}

# --- Clear display ---
ssd1306_clear() {
    # Set column and page to 0
    ssd_cmd 0x21; ssd_cmd 0x00; ssd_cmd 0x7F  # column 0-127
    ssd_cmd 0x22; ssd_cmd 0x00; ssd_cmd 0x07  # page 0-7
    # Write 1024 zero bytes (128x64/8)
    for i in $(seq 1 1024); do
        ssd_data 0x00
    done
}

# --- Write a character at current cursor position ---
ssd1306_char() {
    local ascii=$1
    if [ -z "${FONT[$ascii]}" ]; then
        ascii=32  # default to space
    fi
    for byte in ${FONT[$ascii]}; do
        ssd_data "0x$byte"
    done
    ssd_data 0x00  # 1px spacing between chars
}

# --- Write a string on a given page (row) ---
# Usage: ssd1306_text <page 0-7> <string>
ssd1306_text() {
    local page=$1
    shift
    local text="$*"

    # Set cursor to page, column 0
    ssd_cmd 0x22; ssd_cmd "$page"; ssd_cmd "$page"  # page
    ssd_cmd 0x21; ssd_cmd 0x00; ssd_cmd 0x7F        # column 0-127

    # Max 21 chars per line (21 * 6 = 126 pixels)
    local i=0
    while [ $i -lt ${#text} ] && [ $i -lt 21 ]; do
        local c="${text:$i:1}"
        # Get ASCII value
        local ascii=$(printf '%d' "'$c")
        ssd1306_char "$ascii"
        i=$((i + 1))
    done
    # Clear rest of line
    local remaining=$(( (21 - i) * 6 + 2 ))
    for j in $(seq 1 $remaining); do
        ssd_data 0x00
    done
}

# --- Get current core name ---
get_core() {
    local cmd=$(ps -o args= | grep '/media/fat/MiSTer' | grep -v grep | head -1)
    if echo "$cmd" | grep -q '\.rbf'; then
        basename "$(echo "$cmd" | grep -oE '[^ ]+\.rbf')" .rbf | sed 's/_[0-9]*$//'
    else
        echo "MENU"
    fi
}

# --- Get uptime ---
get_uptime() {
    local secs=$(cat /proc/uptime | cut -d. -f1)
    local mins=$((secs / 60))
    local hours=$((mins / 60))
    mins=$((mins % 60))
    echo "${hours}h ${mins}m"
}

# --- Get IP address ---
get_ip() {
    ip addr show eth0 2>/dev/null | grep 'inet ' | awk '{print $2}' | cut -d/ -f1
}

# --- Get memory usage ---
get_mem() {
    free -m | awk '/^Mem:/{printf "%dM/%dM", $3, $2}'
}

# --- Get CPU temp if available ---
get_temp() {
    local t=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)
    if [ -n "$t" ]; then
        echo "$((t / 1000))C"
    else
        echo "N/A"
    fi
}

# --- Get USB device count ---
get_usb_devices() {
    ls /sys/bus/usb/devices/*/product 2>/dev/null | wc -l
}

# --- Status pages ---

page_main() {
    local core=$(get_core)
    local ip=$(get_ip)
    local uptime=$(get_uptime)
    ssd1306_text 0 "  MiSTer DE1-SoC"
    ssd1306_text 1 "===================="
    ssd1306_text 2 "Core: $core"
    ssd1306_text 3 "IP:   ${ip:-no network}"
    ssd1306_text 4 "Up:   $uptime"
    ssd1306_text 5 ""
    ssd1306_text 6 "Video: 640x480 VGA"
    ssd1306_text 7 "Scan:  Doubled"
}

page_system() {
    local mem=$(get_mem)
    local temp=$(get_temp)
    local usb=$(get_usb_devices)
    local load=$(cat /proc/loadavg | cut -d' ' -f1-3)
    ssd1306_text 0 "  System Status"
    ssd1306_text 1 "===================="
    ssd1306_text 2 "Mem:  $mem"
    ssd1306_text 3 "Temp: $temp"
    ssd1306_text 4 "USB:  $usb devices"
    ssd1306_text 5 "Load: $load"
    ssd1306_text 6 ""
    ssd1306_text 7 "Kernel: $(uname -r)"
}

page_cores() {
    ssd1306_text 0 "  Available Cores"
    ssd1306_text 1 "===================="
    local row=2
    for rbf in /media/fat/*.rbf; do
        [ "$row" -gt 7 ] && break
        local name=$(basename "$rbf" .rbf | sed 's/_[0-9]*$//')
        [ "$name" = "menu" ] && continue
        ssd1306_text $row " $name"
        row=$((row + 1))
    done
    while [ "$row" -le 7 ]; do
        ssd1306_text $row ""
        row=$((row + 1))
    done
}

page_network() {
    local ip=$(get_ip)
    local mac=$(cat /sys/class/net/eth0/address 2>/dev/null)
    local rx=$(cat /sys/class/net/eth0/statistics/rx_bytes 2>/dev/null)
    local tx=$(cat /sys/class/net/eth0/statistics/tx_bytes 2>/dev/null)
    rx=$((${rx:-0} / 1024))
    tx=$((${tx:-0} / 1024))
    ssd1306_text 0 "  Network"
    ssd1306_text 1 "===================="
    ssd1306_text 2 "IP:  ${ip:-disconnected}"
    ssd1306_text 3 "MAC: ${mac:-unknown}"
    ssd1306_text 4 "RX:  ${rx}KB"
    ssd1306_text 5 "TX:  ${tx}KB"
    ssd1306_text 6 "SSH: port 22"
    ssd1306_text 7 "FTP: port 21"
}

# --- Main loop ---
main() {
    echo "MiSTer DE1-SoC OLED Status Display"
    echo "I2C bus: $I2C_BUS, address: $I2C_ADDR"
    echo "Initializing SSD1306..."

    ssd1306_init
    ssd1306_clear

    echo "Display ready. Cycling pages every ${PAGE_INTERVAL}s."
    echo "Press Ctrl-C to stop."

    local page=0
    while true; do
        case $((page % 4)) in
            0) page_main ;;
            1) page_system ;;
            2) page_cores ;;
            3) page_network ;;
        esac
        page=$((page + 1))
        sleep "$PAGE_INTERVAL"
    done
}

trap 'echo "Shutting down..."; ssd_cmd 0xAE; exit 0' INT TERM
main
