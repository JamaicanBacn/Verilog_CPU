#!/usr/bin/env bash
# Build on the Linux filesystem, away from the Windows checkout.
set -euo pipefail
root="$HOME/.local/share/md32"
revision=129eaa195093de986dda812ba283f923f6883062
mkdir -p "$root/spike-src"
cd "$root/spike-src"
if [[ ! -d .git ]]; then
    git init
    git fetch --depth 1 https://github.com/riscv-software-src/riscv-isa-sim.git "$revision"
    git checkout --detach "$revision"
fi
if [[ $(git rev-parse HEAD) != "$revision" ]]; then
    echo "Unexpected Spike revision in $PWD" >&2
    exit 1
fi
git submodule update --init --recursive --depth 1
mkdir -p build
cd build
../configure --prefix="$root/spike" CXXFLAGS="-O1 -g0" CFLAGS="-O2 -g0"
make -j "${JOBS:-4}"
make install
