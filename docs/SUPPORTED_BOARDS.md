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
| R1000** | Seeed reComputer R1000 v1.1 | expander line 2 | expander line 0 | expander line 1 |
| R1000_V10** | Seeed reComputer R1000 v1.0 | expander line 2 | expander line 0 | expander line 1 |

*\*PG1302 requires **3.3V power jumper** (not 5V) on Pi 4 and Pi 5. See [PG1302 Power Jumper](#pg1302-power-jumper-pi-45) below.*

*\*\*reComputer R1000: lines of the I2C port expander, other SPI and I2C device than the
default; not yet confirmed on hardware. See [Seeed reComputer R1000](#seeed-recomputer-r1000) below.*

## Board Selection

During `./setup-gateway.sh`, you'll be prompted to select your board:

```
Step 1: Select your concentrator board

  1) WM1302     - Seeed Studio WM1302 (SPI version)
  2) PG1302     - Dragino PG1302
  3) LR1302     - Elecrow LR1302
  4) SX1302_WS  - Waveshare SX1302 LoRaWAN Gateway HAT
  5) SEMTECH    - Semtech CoreCell Reference Design
  6) R1000      - Seeed reComputer R1000 v1.1 with WM1302
  7) R1000_V10  - Seeed reComputer R1000 v1.0 with WM1302
  8) Manual configuration

Enter choice [1-8]:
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

### Seeed reComputer R1000

Industrial CM4 carrier; a WM1302 (SPI version) goes into its mini-PCIe slot. The
concentrator is not wired to the 40-pin header, so three things differ from a HAT:

| | R1000 (hardware v1.1) | R1000_V10 (hardware v1.0) | Usual HAT |
|---|---|---|---|
| Reset / power lines | PCA9535 port expander `5-0021` | same expander as `3-0021` | header GPIOs |
| SX1302 reset / power enable / SX1261 reset | expander line 2 / 0 / 1 | line 2 / 0 / 1 | BCM numbers |
| SPI device | `/dev/spidev1.1` | `/dev/spidev0.1` | `/dev/spidev0.0` |
| I2C device (temperature sensor) | `/dev/i2c-6` | `/dev/i2c-3` | `/dev/i2c-1` |

- **Status**: Not yet confirmed on hardware by this project (issue #39). The values come
  from Seeed's device tree overlay ([seeed-linux-dtoverlays](https://github.com/Seeed-Studio/seeed-linux-dtoverlays),
  `reComputer-R100x`) and Seeed's sx1302_hal patches ([meta-seeed-cm4](https://github.com/Seeed-Studio/meta-seeed-cm4)).
- **Header GPIO 17 and 18** are the chip selects of SPI1 on this board. The WM1302
  defaults (reset 17, power 18) must not be used.
- **Setup**: `./setup-gateway.sh --board R1000` (or pick it in the menu). The SPI and
  I2C device are taken from the board definition; `--spi-dev` and `--i2c-dev` override them.
- **Which hardware version?** v1.0 needs the `uart2` or `i2c0` parameter on the
  `dtoverlay=reComputer-R100x` line in `config.txt`; without a parameter it is v1.1.
  `ls /dev/spidev*` shows which SPI device exists.
- **After an update of an existing checkout** the HAL has to be rebuilt once, see
  [I2C Device of the Temperature Sensor](#i2c-device-of-the-temperature-sensor).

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

The manual configuration of the setup wizard accepts all three forms.

### SPI Device

The concentrator is expected at `/dev/spidev0.0`. A board definition can name another
device (6th field in `board.conf.template`), and `--spi-dev <device>` overrides both.
The device is written to `station.conf` (`"device"`) and used for the EUI detection.

### I2C Device of the Temperature Sensor

The SX1302 HAL reads the temperature sensor of the concentrator over I2C and has
`/dev/i2c-1` compiled in. This fork makes it selectable at runtime: the HAL uses the
environment variable `LGW_I2C_DEVICE` when it is set, otherwise `/dev/i2c-1`.

- A board definition can name the device (7th field in `board.conf.template`),
  `--i2c-dev <device>` overrides it. Setup stores it as `I2C_DEV` in `board.conf`.
- The systemd service gets `Environment=LGW_I2C_DEVICE=<device>`; `start-station.sh`
  reads `I2C_DEV` from `board.conf`; Docker takes the `I2C_DEV` variable.
- Boards on the default bus need nothing: no variable is set and nothing changes.

The HAL sources are prepared once, when `deps/lgw1302/platform-corecell` is created.
A checkout that was built before this change needs one rebuild of the HAL to get
the `LGW_I2C_DEVICE` support:

```bash
rm -rf deps/lgw1302/platform-corecell build-corecell-std/lib/liblgw1302.a
make platform=corecell variant=std
```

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
