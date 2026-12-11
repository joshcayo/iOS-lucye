#!/bin/bash
# Build the H870 display test shim (with framebuffer console) and wrap as boot v0.
# Run from WSL2/Linux with an AArch64 GNU cross-compiler.
# Usage: shim/build-lucye-display.sh STOCK_BOOT.img -> shim/out/lucye-display-boot.img
set -euo pipefail
stock=$(realpath "$1")
cd "$(dirname "$0")"
X=${CROSS_COMPILE:-aarch64-linux-gnu-}
command -v "${X}gcc" >/dev/null || X=aarch64-elf-
command -v "${X}gcc" >/dev/null || { echo "need aarch64-linux-gnu-gcc or aarch64-elf-gcc" >&2; exit 1; }

CFLAGS="-O2 -ffreestanding -nostdlib -fno-pic -mgeneral-regs-only -mstrict-align -fno-stack-protector -Wall -Wextra -DLUCYE -DWDT_SECS=${WDT_SECS:-120}"
mkdir -p out/lucye-display
for f in start.S lucye.c pstore.c console.c fdt.c loader.c; do
	${X}gcc $CFLAGS -c "$f" -o "out/lucye-display/${f%.*}.o"
done
# No runtime relocation pass: C objects must contain no absolute relocations.
abs=$(${X}readelf -r out/lucye-display/lucye.o out/lucye-display/pstore.o out/lucye-display/console.o out/lucye-display/fdt.o out/lucye-display/loader.o | grep -c ABS64 || true)
[ "$abs" = 0 ] || { echo "error: $abs absolute relocations in C objects" >&2; exit 1; }
${X}gcc $CFLAGS -static -T shim.ld -Wl,--build-id=none -Wl,--no-warn-rwx-segments -Wl,-N \
	out/lucye-display/start.o out/lucye-display/lucye.o out/lucye-display/pstore.o out/lucye-display/console.o out/lucye-display/fdt.o out/lucye-display/loader.o -o out/lucye-display/shim.elf
${X}objcopy -O binary out/lucye-display/shim.elf out/lucye-display/Image
size=$(${X}nm out/lucye-display/shim.elf | awk '$3=="_end"{print $1}')
[ -n "$size" ] || { echo "could not locate _end in shim" >&2; exit 1; }
truncate -s $((16#$size)) out/lucye-display/Image
../tools/mkboot-v0.sh "$stock" out/lucye-display/Image out/lucye-display-boot.img