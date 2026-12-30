#!/usr/bin/env bash
set -euo pipefail

# Build / test Nomad 965 for Garmin Forerunner 965 (fr965)
# Usage:
#   ./build.sh        -> Build release PRG for USB sideload (bin/Nomad965.prg)
#   ./build.sh iq     -> Export Connect IQ Store / Beta package (bin/Nomad965.iq)
#   ./build.sh test   -> Run Garmin Run No Evil unit tests in simulator (fr965)

KEY_PATH="${CIQ_DEV_KEY:-$HOME/.garmin/developer_key.der}"
OUT_DIR="bin"
mkdir -p "$OUT_DIR"

if [[ ! -f "$KEY_PATH" ]]; then
  echo "Developer key not found at $KEY_PATH"
  echo "Generating a new 4096-bit RSA key at $KEY_PATH ..."
  mkdir -p "$(dirname "$KEY_PATH")"
  openssl genrsa -out "${KEY_PATH%.der}.pem" 4096
  openssl pkcs8 -topk8 -inform PEM -outform DER -in "${KEY_PATH%.der}.pem" -out "$KEY_PATH" -nocrypt
fi

MODE="${1:-prg}"
if [[ "$MODE" == "iq" ]]; then
  echo "Building Connect IQ Store / Private Beta package ($OUT_DIR/Nomad965.iq)..."
  monkeyc -e -f monkey.jungle -o "$OUT_DIR/Nomad965.iq" -y "$KEY_PATH" -r
  echo "Done: $OUT_DIR/Nomad965.iq"
elif [[ "$MODE" == "test" ]]; then
  echo "Building and running Connect IQ unit tests on fr965..."
  monkeyc -d fr965 -f monkey.jungle -o "$OUT_DIR/Nomad965Test.prg" -y "$KEY_PATH" --unit-test
  monkeydo "$OUT_DIR/Nomad965Test.prg" fr965 -t
else
  echo "Building Forerunner 965 sideload binary ($OUT_DIR/Nomad965.prg)..."
  monkeyc -d fr965 -f monkey.jungle -o "$OUT_DIR/Nomad965.prg" -y "$KEY_PATH" -r
  echo "Done: $OUT_DIR/Nomad965.prg"
  echo "Copy $OUT_DIR/Nomad965.prg to GARMIN/APPS/ on your Forerunner 965."
fi
