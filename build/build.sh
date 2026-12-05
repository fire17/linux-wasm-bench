#!/usr/bin/env bash
# Builds the v86 test images: one i386 kernel, an Alpine i686 initrd and a Debian 13 i386 ext2 disk.
# Runs in GitHub Actions only. Every input is pinned (version >= 3 weeks old) and checksum-verified.
set -euo pipefail
KVER=6.6.161
KSHA=7d34405be5cd4989b2a5e9cbefa798e3a175218901271e034af3fe4e840b71c6
AVER=3.24.3
ASHA=a73bd9ed20a5ed1503a0688957add539e10340c7ca1d9e8c06c34a76ddc5f715
# debian:13.6-slim, linux/386 platform manifest (2026-08-25)
DEB_IMG=debian@sha256:0df849183f506f9435e139e203c3dec8743d0d656375ecd78f12e64c43cef283
SNAP=20261110T000000Z
V86VER=0.5.473
V86COMMIT=315b2b0b758703ef0e6cc7b4088d6068f83f3c20
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:?usage: build.sh OUTDIR}
mkdir -p "$OUT/v86"
OUT=$(cd "$OUT" && pwd)
W=$(mktemp -d)
cd "$W"

fetch() { curl -fsSLo "$2" "$1"; echo "$3  $2" | sha256sum -c -; }

# --- v86 runtime ---
# npm pack verifies the tarball against the registry integrity (sha512) for this exact version
(mkdir v86pkg && cd v86pkg && npm pack -q "v86@$V86VER" >/dev/null && tar -xzf "v86-$V86VER.tgz")
cp v86pkg/package/build/libv86.js v86pkg/package/build/v86.wasm "$OUT/v86/"
fetch "https://raw.githubusercontent.com/copy/v86/$V86COMMIT/bios/seabios.bin" "$OUT/v86/seabios.bin" 73e3f359102e3a9982c35fce98eb7cd08f18303ac7f1ba6ebfbe6cdc1c244d98
fetch "https://raw.githubusercontent.com/copy/v86/$V86COMMIT/bios/vgabios.bin" "$OUT/v86/vgabios.bin" a4bc0d80cc3ca028c73dafa8fee396b8d054ce87ebd8abfbd31b06b437607880
sha256sum "$OUT"/v86/*

# --- Alpine i686 initrd (same userland shape as pwa-linux) ---
fetch "https://dl-cdn.alpinelinux.org/alpine/v${AVER%.*}/releases/x86/alpine-minirootfs-$AVER-x86.tar.gz" alpine.tar.gz $ASHA
mkdir alp && sudo tar -xzf alpine.tar.gz -C alp
sudo install -m 0755 "$HERE/init.sh" alp/init.sh
echo 'nameserver 192.168.86.1' | sudo tee alp/etc/resolv.conf >/dev/null
(cd alp && sudo find . -print0 | sudo cpio --null -o -H newc --quiet) | gzip -9 > "$OUT/alpine-initrd.gz"
echo "alpine_rootfs_du_kb=$(sudo du -sk alp | cut -f1)" >> "$OUT/SIZES"

# --- Debian 13 (trixie) i386 rootfs on an ext2 disk ---
docker pull --platform linux/386 "$DEB_IMG"
docker create --platform linux/386 --name debbase "$DEB_IMG" /bin/true
mkdir debbase && docker export debbase | sudo tar -x -C debbase
echo "debian_slim_du_kb=$(sudo du -sk debbase | cut -f1)" >> "$OUT/SIZES"
cat > Dockerfile <<EOF
FROM --platform=linux/386 $DEB_IMG
RUN rm -f /etc/apt/sources.list.d/debian.sources \\
 && echo 'deb [check-valid-until=no] http://snapshot.debian.org/archive/debian/$SNAP trixie main' > /etc/apt/sources.list \\
 && apt-get -o Acquire::Check-Valid-Until=false update \\
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends python3-minimal ca-certificates \\
 && apt-get clean && rm -rf /var/lib/apt/lists/* \\
 && printf 'deb http://deb.debian.org/debian trixie main\ndeb http://deb.debian.org/debian trixie-updates main\ndeb http://deb.debian.org/debian-security trixie-security main\n' > /etc/apt/sources.list \\
 && dpkg --print-architecture > /ARCH && python3 --version >> /ARCH
EOF
docker build --platform linux/386 -t debpy .
docker create --platform linux/386 --name debpy debpy /bin/true
mkdir deb && docker export debpy | sudo tar -x -C deb
cat deb/ARCH
sudo install -m 0755 "$HERE/init.sh" deb/init.sh
echo 'nameserver 192.168.86.1' | sudo tee deb/etc/resolv.conf >/dev/null
DU=$(sudo du -sk deb | cut -f1)
echo "debian_py_du_kb=$DU" >> "$OUT/SIZES"
# disk = rootfs + 160 MiB headroom for apt lists / installs
SZ=$(( (DU / 1024) + 160 ))
sudo mke2fs -q -t ext2 -d deb -L debroot "$OUT/debian.ext2" "${SZ}M"
sudo chown "$(id -u)" "$OUT/debian.ext2"
echo "debian_ext2_bytes=$(stat -c %s "$OUT/debian.ext2")" >> "$OUT/SIZES"
echo "debian_ext2_zstd19_bytes=$(zstd -19 -T0 -q -c "$OUT/debian.ext2" | wc -c)" >> "$OUT/SIZES"
echo "debian_rootfs_tar_gz_bytes=$(sudo tar -C deb -c . | gzip -9 | wc -c)" >> "$OUT/SIZES"

# --- kernel: pwa-linux's tinyconfig set + IDE/ext2 disk + gzip initrd ---
fetch "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$KVER.tar.xz" linux.tar.xz $KSHA
tar -xJf linux.tar.xz
cd "linux-$KVER"
make ARCH=i386 tinyconfig >/dev/null
C=scripts/config
for o in PRINTK EARLY_PRINTK TTY SERIAL_8250 SERIAL_8250_CONSOLE UNIX98_PTYS \
         BINFMT_ELF BINFMT_SCRIPT PROC_FS PROC_SYSCTL SYSFS DEVTMPFS TMPFS SHMEM \
         FUTEX EPOLL SIGNALFD TIMERFD EVENTFD AIO POSIX_TIMERS MULTIUSER FILE_LOCKING \
         SYSVIPC INOTIFY_USER FHANDLE ADVISE_SYSCALLS NET UNIX INET BLK_DEV_INITRD RD_GZIP DEVTMPFS_MOUNT \
         RTC_CLASS RTC_DRV_CMOS RTC_HCTOSYS HZ_100 \
         PCI PCI_GOANY NETDEVICES ETHERNET NET_VENDOR_8390 NE2K_PCI PACKET IP_MULTICAST IP_PNP \
         BLOCK SCSI BLK_DEV_SD ATA ATA_SFF ATA_BMDMA ATA_PIIX ATA_GENERIC PATA_LEGACY EXT4_FS EXT4_USE_FOR_EXT2 \
         NO_HZ_IDLE HIGH_RES_TIMERS NOHIGHMEM KERNEL_GZIP COMPAT_32BIT_TIME RT_MUTEXES FUTEX_PI; do
  $C --enable "$o"
done
$C --disable KERNEL_XZ --disable VT --disable SMP --disable HZ_250 --disable HZ_1000
make ARCH=i386 olddefconfig >/dev/null
for o in PRINTK SERIAL_8250_CONSOLE BINFMT_ELF DEVTMPFS TMPFS FUTEX BLK_DEV_INITRD RD_GZIP UNIX98_PTYS \
         PCI NET INET UNIX PACKET NE2K_PCI IP_PNP BLOCK ATA_PIIX BLK_DEV_SD EXT4_FS COMPAT_32BIT_TIME; do
  grep -q "^CONFIG_$o=y" .config || { echo "missing CONFIG_$o"; exit 1; }
done
make ARCH=i386 -j"$(nproc)" bzImage >/dev/null
cp arch/x86/boot/bzImage "$OUT/bzImage"
cp .config "$OUT/kernel.config"
cd "$OUT"
echo "bzImage_bytes=$(stat -c %s bzImage)" >> SIZES
echo "alpine_initrd_gz_bytes=$(stat -c %s alpine-initrd.gz)" >> SIZES
echo "v86_wasm_bytes=$(stat -c %s v86/v86.wasm)" >> SIZES
echo "libv86_js_bytes=$(stat -c %s v86/libv86.js)" >> SIZES
cat SIZES
