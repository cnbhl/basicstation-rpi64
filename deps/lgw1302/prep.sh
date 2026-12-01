#!/bin/bash

# --- Revised 3-Clause BSD License ---
# Copyright Semtech Corporation 2022. All rights reserved.
#
# Redistribution and use in source and binary forms, with or without modification,
# are permitted provided that the following conditions are met:
#
#     * Redistributions of source code must retain the above copyright notice,
#       this list of conditions and the following disclaimer.
#     * Redistributions in binary form must reproduce the above copyright notice,
#       this list of conditions and the following disclaimer in the documentation
#       and/or other materials provided with the distribution.
#     * Neither the name of the Semtech corporation nor the names of its
#       contributors may be used to endorse or promote products derived from this
#       software without specific prior written permission.
#
# THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
# ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
# WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
# DISCLAIMED. IN NO EVENT SHALL SEMTECH CORPORATION. BE LIABLE FOR ANY DIRECT,
# INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING,
# BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
# DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
# LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
# OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF
# ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

set -e
cd $(dirname $0)

lgwversion="V${lgwversion:-2.1.0}"

if [[ ! -d git-repo ]]; then
    git clone https://github.com/Lora-net/sx1302_hal.git git-repo
fi

if [[ -z "${platform}" ]] || [[ -z "${variant}" ]]; then
    echo "Expecting env vars platform/variant to be set - comes naturally if called from a makefile"
    echo "If calling manually try: variant=std platform=corecell $0"
    exit 1
fi

if [[ ! -d platform-${platform} ]]; then
    (cd git-repo && git checkout tags/${lgwversion})
    git clone -b ${lgwversion} git-repo platform-${platform}

    cd platform-${platform}
    if [ -f ../${lgwversion}-${platform}.patch ]; then
        echo "Applying ${lgwversion}-${platform}.patch ..."
        git apply ../${lgwversion}-${platform}.patch
    fi

    # Make temperature sensor optional (some boards like Dragino PG1302 don't have one)
    # This is more robust than a patch file since line numbers can shift
    echo "Applying temperature sensor bypass..."

    # Fix 1: Don't fail lgw_start() when no temp sensor found
    sed -i.bak \
        -e '/if (i == sizeof I2C_PORT_TEMP_SENSOR) {/,/return LGW_HAL_ERROR;/{
            s/ERROR_PRINTF("no temperature sensor found/INFO_PRINTF("no temperature sensor found, temperature compensation disabled/
            s/return LGW_HAL_ERROR;/\/* Continue without temp sensor - boards like Dragino PG1302 dont have one *\//
        }' \
        libloragw/src/loragw_hal.c

    # Fix 2: Don't fail lgw_receive() when temp reading fails - use default temperature
    sed -i \
        -e '/Apply RSSI temperature compensation/,/return LGW_HAL_ERROR;/{
            s/ERROR_PRINTF("failed to get current temperature/DEBUG_PRINTF("no temp sensor, using default temperature/
            s/return LGW_HAL_ERROR;/current_temperature = 25.0; \/* default temp when no sensor *\//
        }' \
        libloragw/src/loragw_hal.c

    rm -f libloragw/src/loragw_hal.c.bak

    # Make the I2C device of the temperature sensor selectable at runtime.
    # The HAL hardcodes /dev/i2c-1; carrier boards such as the Seeed reComputer
    # R1000 have the sensor on another bus (issue #39). The environment variable
    # LGW_I2C_DEVICE overrides the default, an unset or empty variable keeps it.
    echo "Applying runtime I2C device selection (LGW_I2C_DEVICE)..."
    sed -i \
        -e 's|^#include <stdint.h>.*|&\
#include <stdlib.h>        /* getenv */|' \
        -e 's|^#define I2C_DEVICE  *"/dev/i2c-1".*|#define I2C_DEVICE_DEFAULT  "/dev/i2c-1"\
#define I2C_DEVICE          lgw_i2c_device()\
\
/* I2C device of the board: environment variable LGW_I2C_DEVICE or the default */\
static inline const char* lgw_i2c_device (void) {\
    const char* dev = getenv("LGW_I2C_DEVICE");\
    return (dev != NULL \&\& dev[0] != 0) ? dev : I2C_DEVICE_DEFAULT;\
}|' \
        libloragw/inc/loragw_i2c.h
    # The HAL's own I2C test program concatenates the macro into a string literal
    sed -i -e 's|" I2C_DEVICE "|" I2C_DEVICE_DEFAULT "|' libloragw/tst/test_loragw_i2c.c

    if ! grep -q 'getenv("LGW_I2C_DEVICE")' libloragw/inc/loragw_i2c.h; then
        echo "ERROR: could not apply the LGW_I2C_DEVICE change to loragw_i2c.h" >&2
        exit 1
    fi
fi
