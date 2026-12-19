#!/usr/bin/env bash
# Download the Accellera UVM reference library (IEEE 1800.2) into third_party/uvm-core
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$ROOT/third_party"
if [ -d "$ROOT/third_party/uvm-core/src" ]; then
    echo "UVM already present: $ROOT/third_party/uvm-core/src"
else
    git clone --depth 1 https://github.com/accellera-official/uvm-core.git "$ROOT/third_party/uvm-core"
fi
echo "export UVM_HOME=$ROOT/third_party/uvm-core/src"
