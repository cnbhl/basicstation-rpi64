#!/bin/sh
# Reset script for SX1302 CoreCell concentrators on Raspberry Pi
# Supports multiple boards: WM1302 (Seeed), PG1302 (Dragino), and custom configs
# Auto-detects GPIO chip offset for different Raspberry Pi models
# Pins can sit on the 40-pin header or on another GPIO chip (see resolve_pin)

# =============================================================================
# Board Configuration
# =============================================================================
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BOARD_CONF="$SCRIPT_DIR/board.conf"

# Default values (WM1302 for backward compatibility)
SX1302_RESET_BCM=17
SX1302_POWER_EN_BCM=18
BOARD_TYPE="WM1302"

# Load board configuration if available
if [ -f "$BOARD_CONF" ]; then
    # Source the config file (reads BOARD_TYPE, SX1302_RESET_BCM, SX1302_POWER_EN_BCM, ...)
    . "$BOARD_CONF"
    echo "Loaded board configuration: $BOARD_TYPE"
else
    echo "No board.conf found, using default WM1302 configuration"
fi

# Additional GPIO pins (board-specific, can be extended in board.conf)
# SX1261 reset pin - only used by some boards ("none" to skip it)
SX1261_RESET_BCM=${SX1261_RESET_BCM:-5}

# AD5338R reset pin - leave empty to disable
AD5338R_RESET_BCM=${AD5338R_RESET_BCM:-}

# =============================================================================
# Auto-detect GPIO chip base offset for different Raspberry Pi models
# =============================================================================
# The 40-pin header is driven by one GPIO controller, identified by its label:
#   pinctrl-rp1      Raspberry Pi 5 / CM5 (RP1)
#   pinctrl-bcm2711  Raspberry Pi 4 / 400 / CM4
#   pinctrl-bcm2835  Raspberry Pi 1 / 2 / 3 / Zero / Zero 2
# Match the controller by this label, never by chip index or by a generic
# "gpio" substring: newer kernels renumber the chips (Pi 5 on 6.12.115: the
# RP1 header is gpiochip15, the first chips are gpio-brcmstb with base 512),
# and some kernels print debugfs lines without a "GPIOs <base>-<end>" range.
#
# Paths can be overridden (used by the tests).
GPIO_SYSFS_DIR="${GPIO_SYSFS_DIR:-/sys/class/gpio}"
GPIO_DEBUGFS="${GPIO_DEBUGFS:-/sys/kernel/debug/gpio}"
DT_MODEL_FILE="${DT_MODEL_FILE:-/proc/device-tree/model}"
HEADER_GPIO_LABELS="pinctrl-rp1 pinctrl-bcm2711 pinctrl-bcm2835"

detect_gpio_base() {
    # Method 0: explicit override from the environment or board.conf
    case "${GPIO_BASE:-}" in
        ''|*[!0-9]*) ;;
        *)
            echo "GPIO base $GPIO_BASE from GPIO_BASE override" >&2
            echo "$GPIO_BASE"
            return 0
            ;;
    esac

    # Method 1: sysfs chip labels (no root needed)
    for want in $HEADER_GPIO_LABELS; do
        for chip in "$GPIO_SYSFS_DIR"/gpiochip*; do
            [ -f "$chip/label" ] && [ -f "$chip/base" ] || continue
            if [ "$(cat "$chip/label" 2>/dev/null)" = "$want" ]; then
                base=$(cat "$chip/base" 2>/dev/null)
                echo "GPIO base $base from $chip ($want)" >&2
                echo "$base"
                return 0
            fi
        done
    done

    # Method 2: debugfs lines like
    #   "gpiochip15: GPIOs 571-624, parent: platform/1f000d0000.gpio, pinctrl-rp1:"
    # (requires root; lines without a range are skipped)
    if [ -r "$GPIO_DEBUGFS" ]; then
        for want in $HEADER_GPIO_LABELS; do
            base=$(sed -n "s/^gpiochip[0-9]*: GPIOs \([0-9]*\)-[0-9]*,.* $want:.*/\1/p" \
                   "$GPIO_DEBUGFS" 2>/dev/null | head -n 1)
            if [ -n "$base" ]; then
                echo "GPIO base $base from $GPIO_DEBUGFS ($want)" >&2
                echo "$base"
                return 0
            fi
        done
    fi

    # Method 3: Fallback - detect by Raspberry Pi model
    base=0
    if [ -f "$DT_MODEL_FILE" ]; then
        model=$(tr -d '\000' < "$DT_MODEL_FILE" 2>/dev/null)
        case "$model" in
            *"Raspberry Pi 5"*|*"Raspberry Pi Compute Module 5"*)
                base=571
                ;;
            *"Raspberry Pi 4"*|*"Raspberry Pi 3"*|*"Raspberry Pi Compute Module"*)
                base=512
                ;;
            *"Raspberry Pi"*)
                # Older models (Pi 1, Pi 2, Pi Zero)
                base=0
                ;;
        esac
    fi
    echo "GPIO base $base from model fallback" >&2
    echo "$base"
}

# =============================================================================
# Resolve pin specifications to sysfs GPIO numbers
# =============================================================================
# A pin in board.conf (SX1302_RESET_BCM, SX1302_POWER_EN_BCM, SX1261_RESET_BCM,
# AD5338R_RESET_BCM) can be given as:
#   17          BCM number on the 40-pin header       -> <header base> + 17
#   5-0021/2    line 2 of the GPIO chip labelled "5-0021", for carrier boards
#               that wire the concentrator to another GPIO chip such as an
#               I2C port expander                      -> <chip base> + 2
#   *-0021/2    the label may be a shell pattern; it must match exactly one
#               chip (Seeed reComputer R1000: the expander is "5-0021" on
#               hardware v1.1 and "3-0021" on v1.0)
#   none        pin not connected on this board        -> skipped
# Chip labels are listed in /sys/class/gpio/gpiochip*/label.
resolve_pin() {
    spec="$1"
    case "$spec" in
        ''|none|NONE|-)
            return 0
            ;;
        */*)
            chip_pattern=${spec%/*}
            line=${spec##*/}
            case "$line" in
                ''|*[!0-9]*)
                    echo "ERROR: invalid GPIO '$spec' (expected <chip label>/<line number>)" >&2
                    return 1
                    ;;
            esac
            found=""
            for chip in "$GPIO_SYSFS_DIR"/gpiochip*; do
                [ -f "$chip/label" ] && [ -f "$chip/base" ] || continue
                chip_label=$(cat "$chip/label" 2>/dev/null)
                # shellcheck disable=SC2254  # the pattern is meant to glob
                case "$chip_label" in
                    $chip_pattern) ;;
                    *) continue ;;
                esac
                if [ -n "$found" ]; then
                    echo "ERROR: GPIO '$spec' matches more than one chip ('$found_label' and '$chip_label')" >&2
                    return 1
                fi
                found="$chip"
                found_label="$chip_label"
            done
            if [ -z "$found" ]; then
                echo "ERROR: no GPIO chip labelled '$chip_pattern' found (GPIO '$spec')" >&2
                return 1
            fi
            if [ -f "$found/ngpio" ]; then
                ngpio=$(cat "$found/ngpio" 2>/dev/null)
                if [ "$line" -ge "${ngpio:-0}" ]; then
                    echo "ERROR: GPIO '$spec': chip '$found_label' has only ${ngpio:-0} lines" >&2
                    return 1
                fi
            fi
            echo $(( $(cat "$found/base" 2>/dev/null) + line ))
            ;;
        *[!0-9]*)
            echo "ERROR: invalid GPIO '$spec' (expected BCM number, <chip label>/<line> or none)" >&2
            return 1
            ;;
        *)
            echo $((GPIO_BASE + spec))
            ;;
    esac
}

# Print one line of the pin mapping: describe_pin <name> <spec> <sysfs number>
describe_pin() {
    if [ -z "$3" ]; then
        echo "  $1 not used"
        return 0
    fi
    case "$2" in
        */*) echo "  $1 $2 -> sysfs $3" ;;
        *)   echo "  $1 BCM $2 -> sysfs $3" ;;
    esac
}

GPIO_BASE=$(detect_gpio_base)

PIN_ERROR=0
SX1302_RESET_PIN=$(resolve_pin "$SX1302_RESET_BCM") || PIN_ERROR=1
SX1302_POWER_EN_PIN=$(resolve_pin "$SX1302_POWER_EN_BCM") || PIN_ERROR=1
SX1261_RESET_PIN=$(resolve_pin "$SX1261_RESET_BCM") || PIN_ERROR=1
AD5338R_RESET_PIN=$(resolve_pin "$AD5338R_RESET_BCM") || PIN_ERROR=1

echo "Board: $BOARD_TYPE"
echo "Detected GPIO base offset: $GPIO_BASE"
describe_pin "SX1302 Reset:   " "$SX1302_RESET_BCM" "$SX1302_RESET_PIN"
describe_pin "SX1302 Power EN:" "$SX1302_POWER_EN_BCM" "$SX1302_POWER_EN_PIN"
describe_pin "SX1261 Reset:   " "$SX1261_RESET_BCM" "$SX1261_RESET_PIN"
if [ -n "$AD5338R_RESET_PIN" ]; then
    describe_pin "AD5338R Reset:  " "$AD5338R_RESET_BCM" "$AD5338R_RESET_PIN"
fi

if [ "$PIN_ERROR" -ne 0 ]; then
    echo "ERROR: GPIO configuration of board '$BOARD_TYPE' could not be resolved, see above" >&2
    exit 1
fi

WAIT_GPIO() { sleep 0.1; }

export_gpio() {
  pin="$1"
  [ -z "$pin" ] && return 0
  [ -d "$GPIO_SYSFS_DIR/gpio$pin" ] && return 0
  echo "$pin" > "$GPIO_SYSFS_DIR/export" 2>/dev/null || {
    echo "WARN: cannot export GPIO$pin (check numbering/offset)"
    return 0
  }
  WAIT_GPIO
}

set_dir() {
  pin="$1"; dir="$2"
  [ -z "$pin" ] && return 0
  echo "$dir" > "$GPIO_SYSFS_DIR/gpio$pin/direction" 2>/dev/null || true
  WAIT_GPIO
}

set_val() {
  pin="$1"; val="$2"
  [ -z "$pin" ] && return 0
  echo "$val" > "$GPIO_SYSFS_DIR/gpio$pin/value" 2>/dev/null || true
  WAIT_GPIO
}

unexport_gpio() {
  pin="$1"
  [ -z "$pin" ] && return 0
  [ -d "$GPIO_SYSFS_DIR/gpio$pin" ] || return 0
  echo "$pin" > "$GPIO_SYSFS_DIR/unexport" 2>/dev/null || true
  WAIT_GPIO
}

init() {
  export_gpio "$SX1302_RESET_PIN"
  export_gpio "$SX1261_RESET_PIN"
  export_gpio "$SX1302_POWER_EN_PIN"
  export_gpio "$AD5338R_RESET_PIN"

  set_dir "$SX1302_RESET_PIN" "out"
  set_dir "$SX1261_RESET_PIN" "out"
  set_dir "$SX1302_POWER_EN_PIN" "out"
  set_dir "$AD5338R_RESET_PIN" "out"
}

reset() {
  [ -n "$SX1302_RESET_PIN" ] && echo "CoreCell reset through GPIO$SX1302_RESET_PIN..."
  [ -n "$SX1261_RESET_PIN" ] && echo "SX1261 reset through GPIO$SX1261_RESET_PIN..."
  [ -n "$SX1302_POWER_EN_PIN" ] && echo "CoreCell power enable through GPIO$SX1302_POWER_EN_PIN..."
  [ -n "$AD5338R_RESET_PIN" ] && echo "CoreCell ADC reset through GPIO$AD5338R_RESET_PIN..."

  set_val "$SX1302_POWER_EN_PIN" 1

  set_val "$SX1302_RESET_PIN" 1
  set_val "$SX1302_RESET_PIN" 0

  # optional SX1261
  set_val "$SX1261_RESET_PIN" 0
  set_val "$SX1261_RESET_PIN" 1

  # optional AD5338R
  if [ -n "$AD5338R_RESET_PIN" ]; then
    set_val "$AD5338R_RESET_PIN" 0
    set_val "$AD5338R_RESET_PIN" 1
  fi
}

term() {
  unexport_gpio "$SX1302_RESET_PIN"
  unexport_gpio "$SX1261_RESET_PIN"
  unexport_gpio "$SX1302_POWER_EN_PIN"
  unexport_gpio "$AD5338R_RESET_PIN"
}

case "$1" in
  start)  term; init; reset ;;
  stop)   reset; term ;;
  detect) ;;  # only print the detected pin mapping above, touch no GPIO
  *) echo "Usage: $0 {start|stop|detect}"; exit 1 ;;
esac

exit 0
