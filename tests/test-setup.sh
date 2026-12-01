#!/bin/bash
#
# test-setup.sh - Unit tests for setup-gateway.sh functions
#
# This script tests individual functions from the setup libraries.
#
# Usage:
#   ./tests/test-setup.sh           # Run all tests
#   ./tests/test-setup.sh -v        # Verbose output
#

set -euo pipefail

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TEST_DIR="$(cd "$(dirname "$0")" && pwd)"

# Source mock environment
source "$TEST_DIR/mock-environment.sh"

# Test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0
VERBOSE=false

#######################################
# Test Framework
#######################################

run_test() {
    local test_name="$1"
    local test_func="$2"

    (( ++TESTS_RUN ))
    echo ""
    echo "Running: $test_name"

    if $test_func; then
        (( ++TESTS_PASSED ))
        echo "  Result: PASSED"
    else
        (( ++TESTS_FAILED ))
        echo "  Result: FAILED"
    fi
}

print_summary() {
    echo ""
    echo "========================================"
    echo "Test Summary"
    echo "========================================"
    echo "  Total:  $TESTS_RUN"
    echo "  Passed: $TESTS_PASSED"
    echo "  Failed: $TESTS_FAILED"
    echo ""

    if [[ $TESTS_FAILED -eq 0 ]]; then
        echo "All tests passed!"
        return 0
    else
        echo "Some tests failed."
        return 1
    fi
}

#######################################
# Setup/Teardown
#######################################

setup_test_env() {
    # Create temporary test directory
    TEST_TEMP=$(mktemp -d)
    export TEST_TEMP

    # Source the library files
    source "$SCRIPT_DIR/lib/common.sh"
    source "$SCRIPT_DIR/lib/validation.sh"
    source "$SCRIPT_DIR/lib/file_ops.sh"

    # Set required global variables
    export BOARD_CONF_TEMPLATE="$SCRIPT_DIR/examples/corecell/cups-ttn/board.conf.template"
    export NON_INTERACTIVE=false
    export CURRENT_LOG_LEVEL=$LOG_LEVEL_INFO

    # Initialize logging to temp file
    init_logging "$TEST_TEMP/test.log"
}

teardown_test_env() {
    # Clean up temporary directory
    if [[ -n "${TEST_TEMP:-}" && -d "$TEST_TEMP" ]]; then
        rm -rf "$TEST_TEMP"
    fi
}

#######################################
# Validation Tests
#######################################

test_validate_eui_valid() {
    local result=true

    # Valid EUIs
    validate_eui "AABBCCDDEEFF0011" || result=false
    validate_eui "0123456789ABCDEF" || result=false
    validate_eui "0123456789abcdef" || result=false

    $result
}

test_validate_eui_invalid() {
    local result=true

    # Invalid EUIs (should return false)
    validate_eui "AABBCCDD" && result=false  # Too short
    validate_eui "AABBCCDDEEFF00112233" && result=false  # Too long
    validate_eui "GGHHIIJJKKLLMMNN" && result=false  # Invalid hex chars
    validate_eui "" && result=false  # Empty

    $result
}

test_validate_region_valid() {
    local result=true

    validate_region "eu1" || result=false
    validate_region "nam1" || result=false
    validate_region "au1" || result=false

    $result
}

test_validate_region_invalid() {
    local result=true

    validate_region "eu2" && result=false
    validate_region "us1" && result=false
    validate_region "EUR" && result=false
    validate_region "" && result=false

    $result
}

test_validate_board_type_valid() {
    local result=true

    validate_board_type "WM1302" || result=false
    validate_board_type "PG1302" || result=false
    validate_board_type "LR1302" || result=false
    validate_board_type "SX1302_WS" || result=false
    validate_board_type "SEMTECH" || result=false
    validate_board_type "R1000" || result=false
    validate_board_type "R1000_V10" || result=false

    $result
}

test_validate_board_type_invalid() {
    local result=true

    validate_board_type "INVALID_BOARD" && result=false
    validate_board_type "wm1302" && result=false  # Case sensitive
    validate_board_type "" && result=false

    $result
}

test_validate_gpio_valid() {
    local result=true

    validate_gpio "0" || result=false
    validate_gpio "17" || result=false
    validate_gpio "27" || result=false

    $result
}

test_validate_gpio_invalid() {
    local result=true

    validate_gpio "28" && result=false
    validate_gpio "-1" && result=false
    validate_gpio "abc" && result=false
    validate_gpio "" && result=false

    $result
}

test_validate_antenna_gain_valid() {
    local result=true

    validate_antenna_gain "0" || result=false
    validate_antenna_gain "3" || result=false
    validate_antenna_gain "5.5" || result=false
    validate_antenna_gain "15" || result=false
    validate_antenna_gain "2.15" || result=false

    $result
}

test_validate_antenna_gain_invalid() {
    local result=true

    validate_antenna_gain "16" && result=false
    validate_antenna_gain "-1" && result=false
    validate_antenna_gain "abc" && result=false
    validate_antenna_gain "" && result=false
    validate_antenna_gain "20" && result=false

    $result
}

test_get_board_config() {
    local result=true

    # Test getting config for a known board
    if get_board_config "WM1302"; then
        [[ "$SX1302_RESET_BCM" == "17" ]] || result=false
        [[ "$SX1302_POWER_EN_BCM" == "18" ]] || result=false
    else
        result=false
    fi

    $result
}

test_get_board_config_devices() {
    local result=true

    # Boards without device fields: empty = default devices
    BOARD_SPI_DEV="stale"
    BOARD_I2C_DEV="stale"
    if get_board_config "WM1302"; then
        [[ -z "$BOARD_SPI_DEV" ]] || result=false
        [[ -z "$BOARD_I2C_DEV" ]] || result=false
    else
        result=false
    fi

    # Seeed reComputer R1000 v1.1: pins on the port expander, SPI1, I2C bus 6
    if get_board_config "R1000"; then
        [[ "$SX1302_RESET_BCM" == "*-0021/2" ]] || result=false
        [[ "$SX1302_POWER_EN_BCM" == "*-0021/0" ]] || result=false
        [[ "$SX1261_RESET_BCM" == "*-0021/1" ]] || result=false
        [[ "$BOARD_SPI_DEV" == "/dev/spidev1.1" ]] || result=false
        [[ "$BOARD_I2C_DEV" == "/dev/i2c-6" ]] || result=false
    else
        result=false
    fi

    # Hardware v1.0: same pins, SPI0 and I2C bus 3
    if get_board_config "R1000_V10"; then
        [[ "$SX1302_RESET_BCM" == "*-0021/2" ]] || result=false
        [[ "$BOARD_SPI_DEV" == "/dev/spidev0.1" ]] || result=false
        [[ "$BOARD_I2C_DEV" == "/dev/i2c-3" ]] || result=false
    else
        result=false
    fi

    $result
}

test_validate_pin_spec() {
    local result=true

    validate_pin_spec "0" || result=false
    validate_pin_spec "27" || result=false
    validate_pin_spec "none" || result=false
    validate_pin_spec "5-0021/2" || result=false
    validate_pin_spec "*-0021/15" || result=false

    validate_pin_spec "28" && result=false
    validate_pin_spec "" && result=false
    validate_pin_spec "GPIO17" && result=false
    validate_pin_spec "5-0021/" && result=false
    validate_pin_spec "5-0021/x" && result=false
    validate_pin_spec "/2" && result=false
    # A colon would break the colon-separated board template
    validate_pin_spec "a:b/2" && result=false

    $result
}

test_validate_device_path() {
    local result=true

    validate_device_path "/dev/spidev0.0" || result=false
    validate_device_path "/dev/spidev1.1" || result=false
    validate_device_path "/dev/i2c-6" || result=false

    validate_device_path "" && result=false
    validate_device_path "spidev0.0" && result=false
    validate_device_path "/tmp/x" && result=false
    validate_device_path "/dev/i2c 1" && result=false

    $result
}

test_station_conf_template_spi_device() {
    # The SPI device of the board ends up in station.conf, no placeholder is left
    local result=true
    local out="$TEST_TEMP/station.conf"

    process_template "$SCRIPT_DIR/examples/corecell/cups-ttn/station.conf.template" "$out" \
        "GATEWAY_EUI=AABBCCDDEEFF0011" \
        "INSTALL_DIR=/opt/station" \
        "LOG_FILE=/var/log/station.log" \
        "GPS_DEVICE=\"\"" \
        "PPS_SOURCE=\"fuzzy\"" \
        "ANTENNA_GAIN=0" \
        "SPI_DEV=/dev/spidev1.1" || result=false

    grep -q '"device": "/dev/spidev1.1",' "$out" || result=false
    grep -q '{{' "$out" && result=false

    $result
}

# Runs in a subshell: lib/setup.sh defines functions of its own (print_summary
# among them) that must not replace those of this test script.
test_board_conf_devices_end_to_end() (
    # Board template -> board.conf -> reset_lgw.sh on a fake reComputer R1000
    local result=true out
    local d="$TEST_TEMP/board_conf_e2e"
    mkdir -p "$d/sys"
    # shellcheck source=/dev/null
    source "$SCRIPT_DIR/lib/setup.sh"

    BOARD_CONF="$d/board.conf"
    CLI_SPI_DEV=""
    CLI_I2C_DEV=""

    BOARD_TYPE="R1000"
    get_board_config "$BOARD_TYPE" || result=false
    resolve_board_devices
    [[ "$SPI_DEV" == "/dev/spidev1.1" ]] || result=false
    [[ "$I2C_DEV" == "/dev/i2c-6" ]] || result=false
    write_board_conf "$SX1261_RESET_BCM"
    grep -qx 'SPI_DEV=/dev/spidev1.1' "$BOARD_CONF" || result=false
    grep -qx 'I2C_DEV=/dev/i2c-6' "$BOARD_CONF" || result=false

    make_r1000_sysfs "$d/sys" "5-0021"
    out=$(run_reset_lgw "$d" detect) || result=false
    [[ "$out" == *"Loaded board configuration: R1000"* ]] || result=false
    [[ "$out" == *"-> sysfs 580"* && "$out" == *"-> sysfs 578"* && "$out" == *"-> sysfs 579"* ]] || result=false

    # Command line options win over the board template
    CLI_SPI_DEV="/dev/spidev0.1"
    CLI_I2C_DEV="/dev/i2c-3"
    resolve_board_devices
    [[ "$SPI_DEV" == "/dev/spidev0.1" && "$I2C_DEV" == "/dev/i2c-3" ]] || result=false

    # A standard board writes no device lines: board.conf stays as before
    CLI_SPI_DEV=""
    CLI_I2C_DEV=""
    BOARD_TYPE="WM1302"
    get_board_config "$BOARD_TYPE" || result=false
    resolve_board_devices
    [[ "$SPI_DEV" == "/dev/spidev0.0" && -z "$I2C_DEV" ]] || result=false
    write_board_conf "$SX1261_RESET_BCM"
    grep -q -E '^(SPI_DEV|I2C_DEV)=' "$BOARD_CONF" && result=false
    grep -qx 'SX1302_RESET_BCM=17' "$BOARD_CONF" || result=false

    $result
)

#######################################
# Sanitization Tests
#######################################

test_sanitize_for_sed() {
    local result=true

    # Test basic string (no special chars)
    local input="hello"
    local sanitized
    sanitized=$(sanitize_for_sed "$input")
    [[ "$sanitized" == "hello" ]] || result=false

    # Test string with forward slash
    input="path/to/file"
    sanitized=$(sanitize_for_sed "$input")
    [[ "$sanitized" == "path\\/to\\/file" ]] || result=false

    # Test string with ampersand
    input="foo&bar"
    sanitized=$(sanitize_for_sed "$input")
    [[ "$sanitized" == "foo\\&bar" ]] || result=false

    $result
}

#######################################
# Confirm Function Tests
#######################################

test_confirm_non_interactive_default_yes() {
    NON_INTERACTIVE=true
    local result=true

    # With default "y", should return true (0)
    if confirm "Test?" "y"; then
        result=true
    else
        result=false
    fi

    NON_INTERACTIVE=false
    $result
}

test_confirm_non_interactive_default_no() {
    NON_INTERACTIVE=true
    local result=true

    # With default "n", should return false (1)
    if confirm "Test?" "n"; then
        result=false
    else
        result=true
    fi

    NON_INTERACTIVE=false
    $result
}

#######################################
# File Check Tests
#######################################

test_file_exists() {
    local result=true

    # Create a test file
    echo "test" > "$TEST_TEMP/testfile"

    file_exists "$TEST_TEMP/testfile" || result=false
    file_exists "$TEST_TEMP/nonexistent" && result=false

    $result
}

test_dir_exists() {
    local result=true

    mkdir -p "$TEST_TEMP/testdir"

    dir_exists "$TEST_TEMP/testdir" || result=false
    dir_exists "$TEST_TEMP/nonexistent" && result=false

    $result
}

test_command_exists() {
    local result=true

    command_exists "bash" || result=false
    command_exists "nonexistent_command_12345" && result=false

    $result
}

#######################################
# File Operations Tests (Security)
#######################################

test_write_file_secure_creates_file() {
    local result=true
    local test_file="$TEST_TEMP/secure_test.txt"

    write_file_secure "$test_file" "test content" || result=false
    [[ -f "$test_file" ]] || result=false
    [[ "$(cat "$test_file")" == "test content" ]] || result=false

    $result
}

test_write_file_secure_permissions() {
    local result=true
    local test_file="$TEST_TEMP/perms_test.txt"

    # Test default permissions (600)
    write_file_secure "$test_file" "secret"
    local perms
    perms=$(stat -c '%a' "$test_file" 2>/dev/null || stat -f '%Lp' "$test_file")
    [[ "$perms" == "600" ]] || result=false

    # Test custom permissions (644)
    write_file_secure "$test_file" "public" "644"
    perms=$(stat -c '%a' "$test_file" 2>/dev/null || stat -f '%Lp' "$test_file")
    [[ "$perms" == "644" ]] || result=false

    $result
}

test_write_secret_file_permissions() {
    local result=true
    local test_file="$TEST_TEMP/secret_test.txt"

    write_secret_file "$test_file" "my-secret-key"

    # Should always be 600
    local perms
    perms=$(stat -c '%a' "$test_file" 2>/dev/null || stat -f '%Lp' "$test_file")
    [[ "$perms" == "600" ]] || result=false

    # Content should match
    [[ "$(cat "$test_file")" == "my-secret-key" ]] || result=false

    $result
}

test_write_file_secure_atomic() {
    local result=true
    local test_file="$TEST_TEMP/atomic_test.txt"
    local test_dir="$TEST_TEMP"

    # Write initial content
    write_file_secure "$test_file" "original"

    # Write new content - should be atomic (no partial writes visible)
    write_file_secure "$test_file" "updated"

    # No temp files should remain
    local temp_files
    temp_files=$(find "$test_dir" -name '.tmp.*' 2>/dev/null | wc -l)
    [[ "$temp_files" -eq 0 ]] || result=false

    $result
}

test_process_template_basic() {
    local result=true
    local template="$TEST_TEMP/template.txt"
    local output="$TEST_TEMP/output.txt"

    # Create a simple template
    echo "Hello {{NAME}}, your ID is {{ID}}" > "$template"

    process_template "$template" "$output" "NAME=World" "ID=12345"

    local content
    content=$(cat "$output")
    [[ "$content" == "Hello World, your ID is 12345" ]] || result=false

    $result
}

test_process_template_special_chars() {
    local result=true
    local template="$TEST_TEMP/template_special.txt"
    local output="$TEST_TEMP/output_special.txt"

    # Create template
    echo "Path: {{PATH}}" > "$template"

    # Test with forward slashes (common in paths)
    process_template "$template" "$output" "PATH=/usr/local/bin"

    local content
    content=$(cat "$output")
    [[ "$content" == "Path: /usr/local/bin" ]] || result=false

    # Test with ampersand
    echo "Query: {{QUERY}}" > "$template"
    process_template "$template" "$output" "QUERY=foo&bar=baz"

    content=$(cat "$output")
    [[ "$content" == "Query: foo&bar=baz" ]] || result=false

    $result
}

test_copy_file_with_permissions() {
    local result=true
    local src="$TEST_TEMP/src_file.txt"
    local dst="$TEST_TEMP/dst_file.txt"

    echo "source content" > "$src"

    # Copy with specific permissions
    copy_file "$src" "$dst" "640"

    [[ -f "$dst" ]] || result=false
    [[ "$(cat "$dst")" == "source content" ]] || result=false

    local perms
    perms=$(stat -c '%a' "$dst" 2>/dev/null || stat -f '%Lp' "$dst")
    [[ "$perms" == "640" ]] || result=false

    $result
}

test_copy_file_nonexistent_source() {
    local result=true

    # Should fail for nonexistent source
    if copy_file "$TEST_TEMP/nonexistent" "$TEST_TEMP/dst" 2>/dev/null; then
        result=false
    fi

    $result
}

#######################################
# reset_lgw.sh GPIO base detection Tests
#######################################

# Create a fake sysfs GPIO chip: make_gpiochip <sysfs_dir> <base> <label>
make_gpiochip() {
    local dir="$1/gpiochip$2"
    mkdir -p "$dir"
    echo "$2" > "$dir/base"
    echo "$3" > "$dir/label"
}

# Run "reset_lgw.sh detect" against a fake system and print the detected base.
# Usage: detect_base_for <case_dir> [VAR=value ...]
# <case_dir> may contain sys/ (fake /sys/class/gpio), debug_gpio, model.
detect_base_for() {
    local case_dir="$1"
    shift
    # Run a copy so a local board.conf next to the real script cannot interfere
    cp "$SCRIPT_DIR/examples/corecell/cups-ttn/reset_lgw.sh" "$case_dir/reset_lgw.sh"
    env -i PATH="$PATH" \
        GPIO_SYSFS_DIR="$case_dir/sys" \
        GPIO_DEBUGFS="$case_dir/debug_gpio" \
        DT_MODEL_FILE="$case_dir/model" \
        "$@" \
        sh "$case_dir/reset_lgw.sh" detect 2>/dev/null \
        | sed -n 's/^Detected GPIO base offset: //p'
}

test_gpio_base_pi5_kernel_6_12() {
    # Pi 5 on kernel 6.12.115: brcmstb chips come first (base 512),
    # the RP1 header controller is gpiochip15 with base 571
    local d="$TEST_TEMP/gpio_pi5"
    mkdir -p "$d/sys"
    make_gpiochip "$d/sys" 512 "gpio-brcmstb@107d517c00"
    make_gpiochip "$d/sys" 529 "gpio-brcmstb@107d517c20"
    make_gpiochip "$d/sys" 535 "gpio-brcmstb@107d508500"
    make_gpiochip "$d/sys" 567 "gpio-brcmstb@107d508520"
    make_gpiochip "$d/sys" 571 "pinctrl-rp1"
    cat > "$d/debug_gpio" <<'EOF'
gpiochip11: GPIOs 512-528, parent: platform/107d517c00.gpio, gpio-brcmstb@107d517c00:
gpiochip15: GPIOs 571-624, parent: platform/1f000d0000.gpio, pinctrl-rp1:
EOF
    # No model file: the result must come from the chip labels

    [[ "$(detect_base_for "$d")" == "571" ]]
}

test_gpio_base_pi4() {
    local d="$TEST_TEMP/gpio_pi4"
    mkdir -p "$d/sys"
    make_gpiochip "$d/sys" 504 "raspberrypi-exp-gpio"
    make_gpiochip "$d/sys" 512 "pinctrl-bcm2711"

    [[ "$(detect_base_for "$d")" == "512" ]]
}

test_gpio_base_pi3() {
    local d="$TEST_TEMP/gpio_pi3"
    mkdir -p "$d/sys"
    make_gpiochip "$d/sys" 504 "raspberrypi-exp-gpio"
    make_gpiochip "$d/sys" 512 "pinctrl-bcm2835"

    [[ "$(detect_base_for "$d")" == "512" ]]
}

test_gpio_base_debugfs_only() {
    # No sysfs labels: base comes from the debugfs line of the RP1 controller,
    # not from gpiochip0 or the first chip listed
    local d="$TEST_TEMP/gpio_debugfs"
    mkdir -p "$d/sys"
    cat > "$d/debug_gpio" <<'EOF'
gpiochip11: GPIOs 512-528, parent: platform/107d517c00.gpio, gpio-brcmstb@107d517c00:
 gpio-512 (-                   )
gpiochip12: GPIOs 529-534, parent: platform/107d517c00.gpio, gpio-brcmstb@107d517c20:
gpiochip15: GPIOs 571-624, parent: platform/1f000d0000.gpio, pinctrl-rp1:
EOF

    [[ "$(detect_base_for "$d")" == "571" ]]
}

test_gpio_base_debugfs_without_range() {
    # CM4 kernel prints "gpiochip0: 58 GPIOs, ..." without a base (issue #39):
    # skip that line and fall back to the model
    local d="$TEST_TEMP/gpio_cm4"
    mkdir -p "$d/sys"
    cat > "$d/debug_gpio" <<'EOF'
gpiochip0: 58 GPIOs, parent: platform/fe200000.gpio, pinctrl-bcm2711:
gpiochip1: 8 GPIOs, parent: platform/soc:firmware:gpio, raspberrypi-exp-gpio, can sleep:
EOF
    printf 'Raspberry Pi Compute Module 4 Rev 1.0\0' > "$d/model"

    [[ "$(detect_base_for "$d")" == "512" ]]
}

test_gpio_base_model_fallback() {
    local result=true
    local d="$TEST_TEMP/gpio_model"
    mkdir -p "$d/sys"

    printf 'Raspberry Pi 5 Model B Rev 1.0\0' > "$d/model"
    [[ "$(detect_base_for "$d")" == "571" ]] || result=false

    printf 'Raspberry Pi Compute Module 5 Rev 1.0\0' > "$d/model"
    [[ "$(detect_base_for "$d")" == "571" ]] || result=false

    printf 'Raspberry Pi Zero W Rev 1.1\0' > "$d/model"
    [[ "$(detect_base_for "$d")" == "0" ]] || result=false

    $result
}

test_gpio_base_override() {
    local d="$TEST_TEMP/gpio_override"
    mkdir -p "$d/sys"
    make_gpiochip "$d/sys" 571 "pinctrl-rp1"

    [[ "$(detect_base_for "$d" GPIO_BASE=600)" == "600" ]]
}

#######################################
# reset_lgw.sh pin resolution Tests
# (pins on GPIO chips other than the 40-pin header, issue #39)
#######################################

# Run "reset_lgw.sh <action>" against a fake system and print stdout + stderr.
# Usage: run_reset_lgw <case_dir> <action> [VAR=value ...]
# <case_dir> may contain sys/ (fake /sys/class/gpio) and board.conf.
run_reset_lgw() {
    local case_dir="$1" action="$2"
    shift 2
    cp "$SCRIPT_DIR/examples/corecell/cups-ttn/reset_lgw.sh" "$case_dir/reset_lgw.sh"
    env -i PATH="$PATH" \
        GPIO_SYSFS_DIR="$case_dir/sys" \
        GPIO_DEBUGFS="$case_dir/debug_gpio" \
        DT_MODEL_FILE="$case_dir/model" \
        "$@" \
        sh "$case_dir/reset_lgw.sh" "$action" 2>&1
}

# Fake GPIO chips of a Seeed reComputer R1000 (CM4), as in issue #39:
# header, firmware expander, PCA9535 port expander, touchscreen.
# Usage: make_r1000_sysfs <sysfs_dir> <port expander label>
make_r1000_sysfs() {
    make_gpiochip "$1" 512 "pinctrl-bcm2711";      echo 58 > "$1/gpiochip512/ngpio"
    make_gpiochip "$1" 570 "raspberrypi-exp-gpio"; echo 8  > "$1/gpiochip570/ngpio"
    make_gpiochip "$1" 578 "$2";                   echo 16 > "$1/gpiochip578/ngpio"
    make_gpiochip "$1" 594 "7inch-touchscreen-p";  echo 2  > "$1/gpiochip594/ngpio"
}

# board.conf of the R1000 profile: all three lines on the port expander
write_r1000_board_conf() {
    cat > "$1/board.conf" <<'EOF'
BOARD_TYPE=R1000
SX1302_RESET_BCM=*-0021/2
SX1302_POWER_EN_BCM=*-0021/0
SX1261_RESET_BCM=*-0021/1
EOF
}

test_pin_header_bcm_unchanged() {
    # Plain BCM numbers keep working and keep their output format
    local result=true out
    local d="$TEST_TEMP/pin_bcm"
    mkdir -p "$d/sys"
    make_gpiochip "$d/sys" 512 "pinctrl-bcm2711"
    out=$(run_reset_lgw "$d" detect) || result=false

    [[ "$out" == *"  SX1302 Reset:    BCM 17 -> sysfs 529"* ]] || result=false
    [[ "$out" == *"  SX1302 Power EN: BCM 18 -> sysfs 530"* ]] || result=false
    [[ "$out" == *"  SX1261 Reset:    BCM 5 -> sysfs 517"* ]] || result=false
    $result
}

test_pin_expander_r1000_v11() {
    # Hardware v1.1: port expander on I2C bus 5. Seeed's own reset script
    # uses sysfs 580 (SX1302 reset), 578 (power enable), 579 (SX1261 reset).
    local result=true out
    local d="$TEST_TEMP/pin_r1000_v11"
    mkdir -p "$d/sys"
    make_r1000_sysfs "$d/sys" "5-0021"
    write_r1000_board_conf "$d"
    out=$(run_reset_lgw "$d" detect) || result=false

    [[ "$out" == *"  SX1302 Reset:    *-0021/2 -> sysfs 580"* ]] || result=false
    [[ "$out" == *"  SX1302 Power EN: *-0021/0 -> sysfs 578"* ]] || result=false
    [[ "$out" == *"  SX1261 Reset:    *-0021/1 -> sysfs 579"* ]] || result=false
    $result
}

test_pin_expander_r1000_v10() {
    # Hardware v1.0: same expander, but on I2C bus 3
    local result=true out
    local d="$TEST_TEMP/pin_r1000_v10"
    mkdir -p "$d/sys"
    make_r1000_sysfs "$d/sys" "3-0021"
    write_r1000_board_conf "$d"
    out=$(run_reset_lgw "$d" detect) || result=false

    [[ "$out" == *"-> sysfs 580"* ]] || result=false
    [[ "$out" == *"-> sysfs 578"* ]] || result=false
    [[ "$out" == *"-> sysfs 579"* ]] || result=false
    $result
}

test_pin_none_is_skipped() {
    # "none" pins are neither listed as GPIO nor exported or driven
    local result=true out
    local d="$TEST_TEMP/pin_none"
    mkdir -p "$d/sys"
    make_r1000_sysfs "$d/sys" "5-0021"
    cat > "$d/board.conf" <<'EOF'
BOARD_TYPE=CUSTOM
SX1302_RESET_BCM=5-0021/2
SX1302_POWER_EN_BCM=none
SX1261_RESET_BCM=none
EOF
    out=$(run_reset_lgw "$d" detect) || result=false
    [[ "$out" == *"  SX1302 Reset:    5-0021/2 -> sysfs 580"* ]] || result=false
    [[ "$out" == *"  SX1302 Power EN: not used"* ]] || result=false
    [[ "$out" == *"  SX1261 Reset:    not used"* ]] || result=false

    # "start" writes only to the fake sysfs: the reset line is the only export
    out=$(run_reset_lgw "$d" start) || result=false
    [[ "$out" == *"CoreCell reset through GPIO580..."* ]] || result=false
    [[ "$out" != *"power enable"* ]] || result=false
    [[ "$out" != *"SX1261 reset through"* ]] || result=false
    [[ "$(cat "$d/sys/export" 2>/dev/null)" == "580" ]] || result=false
    $result
}

test_pin_unknown_chip_fails() {
    local result=true out
    local d="$TEST_TEMP/pin_unknown"
    mkdir -p "$d/sys"
    make_gpiochip "$d/sys" 512 "pinctrl-bcm2711"
    write_r1000_board_conf "$d"

    if out=$(run_reset_lgw "$d" start); then result=false; fi
    [[ "$out" == *"no GPIO chip labelled '*-0021' found"* ]] || result=false
    # Nothing may be exported when the configuration cannot be resolved
    [[ ! -e "$d/sys/export" ]] || result=false
    $result
}

test_pin_ambiguous_chip_fails() {
    local result=true out
    local d="$TEST_TEMP/pin_ambiguous"
    mkdir -p "$d/sys"
    make_r1000_sysfs "$d/sys" "5-0021"
    make_gpiochip "$d/sys" 600 "3-0021"
    write_r1000_board_conf "$d"

    if out=$(run_reset_lgw "$d" detect); then result=false; fi
    [[ "$out" == *"matches more than one chip"* ]] || result=false
    $result
}

test_pin_invalid_spec_fails() {
    local result=true out
    local d="$TEST_TEMP/pin_invalid"
    mkdir -p "$d/sys"
    make_r1000_sysfs "$d/sys" "5-0021"

    # Line beyond the 16 lines of the expander
    printf 'BOARD_TYPE=CUSTOM\nSX1302_RESET_BCM=5-0021/16\n' > "$d/board.conf"
    if out=$(run_reset_lgw "$d" detect); then result=false; fi
    [[ "$out" == *"has only 16 lines"* ]] || result=false

    # Not a number, not <label>/<line>, not none
    printf 'BOARD_TYPE=CUSTOM\nSX1302_RESET_BCM=GPIO17\n' > "$d/board.conf"
    if out=$(run_reset_lgw "$d" detect); then result=false; fi
    [[ "$out" == *"invalid GPIO 'GPIO17'"* ]] || result=false

    # Line part is not a number
    printf 'BOARD_TYPE=CUSTOM\nSX1302_RESET_BCM=5-0021/x\n' > "$d/board.conf"
    if out=$(run_reset_lgw "$d" detect); then result=false; fi
    [[ "$out" == *"invalid GPIO '5-0021/x'"* ]] || result=false
    $result
}

#######################################
# Main
#######################################

main() {
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            *)
                echo "Unknown option: $1"
                exit 1
                ;;
        esac
    done

    echo "========================================"
    echo "Setup Function Unit Tests"
    echo "========================================"

    # Setup
    setup_test_env

    # Run validation tests
    run_test "validate_eui - valid inputs" test_validate_eui_valid
    run_test "validate_eui - invalid inputs" test_validate_eui_invalid
    run_test "validate_region - valid inputs" test_validate_region_valid
    run_test "validate_region - invalid inputs" test_validate_region_invalid
    run_test "validate_board_type - valid inputs" test_validate_board_type_valid
    run_test "validate_board_type - invalid inputs" test_validate_board_type_invalid
    run_test "validate_gpio - valid inputs" test_validate_gpio_valid
    run_test "validate_gpio - invalid inputs" test_validate_gpio_invalid
    run_test "validate_antenna_gain - valid inputs" test_validate_antenna_gain_valid
    run_test "validate_antenna_gain - invalid inputs" test_validate_antenna_gain_invalid
    run_test "get_board_config" test_get_board_config
    run_test "get_board_config - SPI/I2C devices" test_get_board_config_devices
    run_test "validate_pin_spec" test_validate_pin_spec
    run_test "validate_device_path" test_validate_device_path

    # Run sanitization tests
    run_test "sanitize_for_sed" test_sanitize_for_sed

    # Run confirm tests
    run_test "confirm - non-interactive default yes" test_confirm_non_interactive_default_yes
    run_test "confirm - non-interactive default no" test_confirm_non_interactive_default_no

    # Run file check tests
    run_test "file_exists" test_file_exists
    run_test "dir_exists" test_dir_exists
    run_test "command_exists" test_command_exists

    # Run file operations tests (security)
    run_test "write_file_secure - creates file" test_write_file_secure_creates_file
    run_test "write_file_secure - permissions" test_write_file_secure_permissions
    run_test "write_secret_file - permissions" test_write_secret_file_permissions
    run_test "write_file_secure - atomic" test_write_file_secure_atomic
    run_test "process_template - basic" test_process_template_basic
    run_test "process_template - special chars" test_process_template_special_chars
    run_test "copy_file - with permissions" test_copy_file_with_permissions
    run_test "copy_file - nonexistent source" test_copy_file_nonexistent_source

    # Run reset_lgw.sh GPIO base detection tests
    run_test "gpio base - Pi 5 on kernel 6.12 (renumbered chips)" test_gpio_base_pi5_kernel_6_12
    run_test "gpio base - Pi 4" test_gpio_base_pi4
    run_test "gpio base - Pi 3" test_gpio_base_pi3
    run_test "gpio base - debugfs only" test_gpio_base_debugfs_only
    run_test "gpio base - debugfs without range (CM4)" test_gpio_base_debugfs_without_range
    run_test "gpio base - model fallback" test_gpio_base_model_fallback
    run_test "gpio base - GPIO_BASE override" test_gpio_base_override

    # Run reset_lgw.sh pin resolution tests
    run_test "pin - BCM numbers on the header unchanged" test_pin_header_bcm_unchanged
    run_test "pin - port expander, reComputer R1000 v1.1" test_pin_expander_r1000_v11
    run_test "pin - port expander, reComputer R1000 v1.0" test_pin_expander_r1000_v10
    run_test "pin - 'none' is skipped" test_pin_none_is_skipped
    run_test "pin - unknown chip fails" test_pin_unknown_chip_fails
    run_test "pin - ambiguous chip pattern fails" test_pin_ambiguous_chip_fails
    run_test "pin - invalid specification fails" test_pin_invalid_spec_fails

    # Run board device tests (SPI/I2C device per board)
    run_test "station.conf - SPI device from board" test_station_conf_template_spi_device
    run_test "board.conf - devices from template to reset_lgw.sh" test_board_conf_devices_end_to_end

    # Teardown
    teardown_test_env

    # Print summary
    print_summary
}

main "$@"
