# Supported Concentrator Boards

This document lists the SX1302/SX1303 LoRaWAN concentrator HATs supported by this fork.

## Quick Reference

| Board | Manufacturer | SX1302 Reset | Power EN | SX1261 Reset |
|-------|--------------|--------------|----------|--------------|
| WM1302 | Seeed Studio | BCM 17 | BCM 18 | BCM 5 |
| PG1302* | Dragino | BCM 23 | BCM 27 | BCM 22 |
| LR1302 | Elecrow | BCM 17 | BCM 18 | BCM 5 |
| SX1302_WS | Waveshare | BCM 23 | BCM 18 | BCM 22 |
| SEMTECH | Semtech Reference | BCM 23 | BCM 18 | BCM 22 |

*\*PG1302 requires **3.3V power jumper** (not 5V) on Pi 4 and Pi 5. See [PG1302 Power Jumper](#pg1302-power-jumper-pi-45) below.*

## Board Selection

During `./setup-gateway.sh`, you'll be prompted to select your board:

```
Step 1: Select your concentrator board

  1) WM1302     - Seeed Studio WM1302 (SPI version)
  2) PG1302     - Dragino PG1302
  3) LR1302     - Elecrow LR1302
  4) SX1302_WS  - Waveshare SX1302 LoRaWAN Gateway HAT
  5) SEMTECH    - Semtech CoreCell Reference Design
  6) CUSTOM     - Enter custom GPIO pins

Enter board number [1-6]:
```

The selected configuration is saved to `examples/corecell/cups-ttn/board.conf`.

## Detailed Board Information

### Seeed Studio WM1302 (SPI)

- **Product page**: [WM1302 Wiki](https://wiki.seeedstudio.com/WM1302_module/)
- **GPIO Configuration**:
  - SX1302 Reset: BCM 17 (physical pin 11)
  - Power Enable: BCM 18 (physical pin 12)
  - SX1261 Reset: BCM 5 (physical pin 29)
- **Notes**: Also available in USB version (not supported by this setup)

### Dragino PG1302

- **Product page**: [Dragino PG1302 Wiki](https://wiki.dragino.com/xwiki/bin/view/Main/User%20Manual%20for%20All%20Gateway%20models/PG1302/)
- **GPIO Configuration**:
  - SX1302 Reset: BCM 23 (physical pin 16)
  - Power Enable: BCM 27 (physical pin 13)
  - SX1261 Reset: BCM 22 (physical pin 15)
- **Notes**:
  - Does NOT have a temperature sensor - this fork includes patches to handle this gracefully
  - **Pi 4/5 require 3.3V power jumper** - see below

#### PG1302 Power Jumper (Pi 4/5)

The PG1302 has a power jumper that selects between 3.3V and 5V power rails. **On Raspberry Pi 4 and Pi 5, you must set this jumper to 3.3V.**

| Raspberry Pi | Power Jumper | Status |
|--------------|--------------|--------|
| Pi Zero, Pi 1, Pi 2, Pi 3 | 5V or 3.3V | Works with either |
| **Pi 4, Pi 5** | **3.3V only** | 5V causes SPI failure |

**Symptoms of wrong jumper setting:**
- `chip version is 0x00 (v0.0)` instead of `0x10 (v1.0)`
- `ERROR: Failed to set SX1250_0 in STANDBY_RC mode`
- All SPI reads return zeros

For the full investigation, see [docs/SX1250_INIT_INVESTIGATION.md](SX1250_INIT_INVESTIGATION.md)

### Elecrow LR1302

- **Product page**: [Elecrow LR1302 Datasheet](https://www.elecrow.com/download/product/CRT01265M/LR1302_LoRaWAN_Hat_for_RPI_DataSheet.pdf)
- **GPIO Configuration**:
  - SX1302 Reset: BCM 17 (physical pin 11)
  - Power Enable: BCM 18 (physical pin 12)
  - SX1261 Reset: BCM 5 (physical pin 29)
- **Notes**: Same pinout as WM1302

### Waveshare SX1302

- **Product page**: [Waveshare SX1302 Wiki](https://www.waveshare.com/wiki/SX1302_LoRaWAN_Gateway_HAT)
- **GPIO Configuration**:
  - SX1302 Reset: BCM 23 (physical pin 16)
  - Power Enable: BCM 18 (physical pin 12)
  - SX1261 Reset: BCM 22 (physical pin 15)
- **Notes**: Follows Semtech reference design pinout

### Semtech CoreCell Reference Design

- **Reference**: [Semtech sx1302_hal](https://github.com/Lora-net/sx1302_hal)
- **GPIO Configuration**:
  - SX1302 Reset: BCM 23 (physical pin 16)
  - Power Enable: BCM 18 (physical pin 12)
  - SX1261 Reset: BCM 22 (physical pin 15)
  - AD5338R Reset: BCM 13 (optional, for full-duplex)

## GPIO Pin Reference

### BCM to Physical Pin Mapping

| BCM | Physical | Common Use |
|-----|----------|------------|
| 5 | 29 | SX1261 Reset (WM1302, LR1302) |
| 13 | 33 | AD5338R Reset (optional) |
| 17 | 11 | SX1302 Reset (WM1302, LR1302) |
| 18 | 12 | Power Enable (most boards) |
| 22 | 15 | SX1261 Reset (PG1302, Waveshare, Semtech) |
| 23 | 16 | SX1302 Reset (PG1302, Waveshare, Semtech) |
| 27 | 13 | Power Enable (PG1302) |

### Raspberry Pi GPIO Base Offsets

The `reset_lgw.sh` script auto-detects the GPIO base offset:

| Raspberry Pi Model | GPIO Base | Example: BCM 23 → sysfs |
|--------------------|-----------|-------------------------|
| Pi 5 | 571 | 594 |
| Pi 4, Pi 3, CM4 | 512 | 535 |
| Pi 2, Pi 1, Zero | 0 | 23 |

The offset is read from the GPIO controller that drives the 40-pin header,
found by its label: `pinctrl-rp1` (Pi 5 / CM5), `pinctrl-bcm2711` (Pi 4 / CM4)
or `pinctrl-bcm2835` (older models). The table above shows typical values; the
script uses whatever base the running kernel reports for that controller.
Check the mapping without touching any GPIO:

```bash
sudo ./reset_lgw.sh detect
```

## Custom Board Configuration

If your board isn't listed, select "CUSTOM" during setup and enter:

1. **SX1302 Reset BCM pin** - GPIO connected to SX1302 reset
2. **Power Enable BCM pin** - GPIO for power control (or same as reset if not separate)
3. **SX1261 Reset BCM pin** - GPIO for SX1261 fine timestamp chip (if present)

The configuration is saved to `board.conf`:

```bash
# Example custom configuration
SX1302_RESET_BCM=23
SX1302_POWER_EN_BCM=18
SX1261_RESET_BCM=22
BOARD_TYPE=CUSTOM
```

### Pins on Another GPIO Chip (Port Expanders)

Some carrier boards do not route the concentrator's reset and power lines to the
40-pin header but to a separate GPIO chip, for example an I2C port expander. In
`board.conf` each pin accepts one of three forms:

| Form | Meaning |
|------|---------|
| `17` | BCM number on the 40-pin header (the GPIO base is added automatically) |
| `5-0021/2` | Line 2 of the GPIO chip whose label is `5-0021` |
| `none` | Pin is not connected on this board and is skipped |

The chip label may be a shell pattern such as `*-0021/2`, as long as it matches
exactly one chip. This helps when the same expander sits on a different I2C bus
depending on the hardware revision.

List the chips and their labels with:

```bash
grep . /sys/class/gpio/gpiochip*/label
```

Example for a Seeed reComputer R1000 (CM4 carrier with a PCA9535 expander at I2C
address 0x21; `5-0021` on hardware v1.1, `3-0021` on v1.0). GPIO 17 and 18 on the
header are the chip selects of SPI1 there and must not be used:

```bash
BOARD_TYPE=CUSTOM
SX1302_RESET_BCM=*-0021/2
SX1302_POWER_EN_BCM=*-0021/0
SX1261_RESET_BCM=*-0021/1
```

Check the result without touching any GPIO:

```bash
sudo ./examples/corecell/cups-ttn/reset_lgw.sh detect
```

The setup wizard only asks for BCM numbers. For pins on another chip, edit
`board.conf` after setup. The reComputer R1000 also needs a different SPI device
(`/dev/spidev1.1` on v1.1) and I2C device than the defaults; see issue #39.

## Adding a New Board

### For Your Local Setup

To add a new board to your local supported list, edit `examples/corecell/cups-ttn/board.conf.template`:

```
BOARD_ID:Description:SX1302_RESET:POWER_EN:SX1261_RESET
```

Example:
```
MYBOARD:My Custom Board:17:18:5
```

### Contributing to This Project

If you have a working configuration for a board not in the list, please contribute it so others can benefit:

1. Fork this repository on GitHub
2. Add your board to `examples/corecell/cups-ttn/board.conf.template`
3. Test that `./setup-gateway.sh` works with your board
4. Submit a Pull Request to [github.com/cnbhl/basicstation-rpi64](https://github.com/cnbhl/basicstation-rpi64)

Include in your PR:
- Board manufacturer and model name
- Link to product page or datasheet
- Verified GPIO pinout (BCM numbers)
- Any special notes (e.g., missing temperature sensor)

## Troubleshooting

### GPIO Permission Errors

If you see "cannot export GPIO" errors:
```bash
# Check if GPIO is already exported
ls /sys/class/gpio/

# Run with sudo
sudo ./reset_lgw.sh start
```

### Wrong GPIO Base Detected

Check what the script detects (`sudo ./reset_lgw.sh detect`). If it is
wrong, override auto-detection by setting `GPIO_BASE` before running, or
permanently by adding `GPIO_BASE=<base>` to `board.conf`:
```bash
export GPIO_BASE=512
./reset_lgw.sh start
```

### Board Not Responding

1. Check SPI is enabled: `ls /dev/spidev*`
2. Verify wiring matches your board's pinout
3. Check dmesg for errors: `dmesg | grep -i spi`
