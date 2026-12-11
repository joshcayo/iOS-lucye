#!/bin/bash
# Build the H870 headless stage-1 shim and wrap it as a boot v0 image.
# Run from WSL2/Linux with an AArch64 GNU cross-compiler; this does not build XNU.
# Usage: shim/build-lucye.sh STOCK_BOOT.img [XNU_PAYLOAD] -> shim/out/lucye-boot.img
set -euo pipefail
stock=$(realpath "$1")
payload=${2:+$(realpath "$2")}
cd "$(dirname "$0")"
X=${CROSS_COMPILE:-aarch64-linux-gnu-}
command -v "${X}gcc" >/dev/null || X=aarch64-elf-
command -v "${X}gcc" >/dev/null || { echo "need aarch64-linux-gnu-gcc or aarch64-elf-gcc" >&2; exit 1; }

CFLAGS="-O2 -ffreestanding -nostdlib -fno-pic -mgeneral-regs-only -mstrict-align -fno-stack-protector -Wall -Wextra -DLUCYE -DWDT_SECS=${WDT_SECS:-120}"
if [ -n "$payload" ]; then
	CFLAGS="$CFLAGS -DLUCYE_PAYLOAD=1"
fi
mkdir -p out/lucye
for f in start.S lucye.c pstore.c console-headless.c fdt.c loader.c; do
	${X}gcc $CFLAGS -c "$f" -o "out/lucye/${f%.*}.o"
done
# No runtime relocation pass: C objects must contain no absolute relocations.
abs=$(${X}readelf -r out/lucye/lucye.o out/lucye/pstore.o out/lucye/console-headless.o out/lucye/fdt.o out/lucye/loader.o | grep -c ABS64 || true)
[ "$abs" = 0 ] || { echo "error: $abs absolute relocations in C objects" >&2; exit 1; }
${X}gcc $CFLAGS -static -T shim.ld -Wl,--build-id=none -Wl,--no-warn-rwx-segments -Wl,-N \
	out/lucye/start.o out/lucye/lucye.o out/lucye/pstore.o out/lucye/console-headless.o out/lucye/fdt.o out/lucye/loader.o -o out/lucye/shim.elf
${X}objcopy -O binary out/lucye/shim.elf out/lucye/Image
size=$(${X}nm out/lucye/shim.elf | awk '$3=="_end"{print $1}')
[ -n "$size" ] || { echo "could not locate _end in shim" >&2; exit 1; }
truncate -s $((16#$size)) out/lucye/Image
if [ -n "$payload" ]; then
		cat "$payload" >> out/lucye/Image
		# Update ARM64 Image header image_size (offset 0x18, 8 bytes LE) to include payload
		total_size=$(stat -c%s out/lucye/Image)
		# Write little-endian uint64 at offset 24
		python3 -c "import struct; f=open('out/lucye/Image','r+b'); f.seek(24); f.write(struct.pack('<Q', $total_size)); f.close()"
	fi
	../tools/mkboot-v0.sh "$stock" out/lucye/Image out/lucye-boot.img
