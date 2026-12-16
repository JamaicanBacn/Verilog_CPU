#!/usr/bin/env bash
# Debian packages need root. Keep the upstream tools in the developer's home.
set -euo pipefail
if [[ ${1:-} == --packages ]]; then
    apt-get update
    apt-get install -y --no-install-recommends ca-certificates git make python3 yosys z3 cvc5
    exit 0
fi

for tool in git make python3 yosys yosys-abc yosys-smtbmc z3 cvc5; do
    command -v "$tool" >/dev/null || {
        echo "Missing $tool. Run make formal-packages as root." >&2
        exit 1
    }
done

root="$HOME/.local/share/md32"
mkdir -p "$root"
# Never switch an existing checkout to another revision or discard local edits.
checkout() {
    local name=$1 revision=$2 ref=$3 dir="$root/$1"
    if [[ ! -e "$dir" ]]; then
        git init -q "$dir"
        git -C "$dir" fetch --depth 1 "https://github.com/YosysHQ/$name.git" "$ref"
        git -C "$dir" checkout -q --detach "$revision"
    fi
    if [[ $(git -C "$dir" rev-parse HEAD) != "$revision" ]] ||
       ! git -C "$dir" diff --quiet HEAD --; then
        echo "Unexpected revision or modified files in $dir" >&2
        exit 1
    fi
}

# Fetch the annotated tag so SBY's make install can embed its version.
checkout sby 1b36b27d90c99f4bd8c732532ccd88e361d5b5d9 refs/tags/v0.52:refs/tags/v0.52
rf=c992aa61fdfe0846c5ed90324c596202a1c69b76
checkout riscv-formal "$rf" "$rf"
make -s -C "$root/sby" install PREFIX="$HOME/.local"
"$HOME/.local/bin/sby" --version
yosys -V
z3 --version
cvc5 --version | head -n 1
echo "RISC-V Formal $rf"
