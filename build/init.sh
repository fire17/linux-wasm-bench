#!/bin/sh
# PID 1 for the benchmark guests (Alpine initrd or Debian ext2 root). Prints @@ markers the page timestamps.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root TERM=dumb
mount -t proc proc /proc; mount -t sysfs sysfs /sys; mount -t devtmpfs devtmpfs /dev 2>/dev/null
mkdir -p /dev/pts /dev/shm; mount -t devpts devpts /dev/pts; mount -t tmpfs tmpfs /tmp; mount -t tmpfs tmpfs /run
exec </dev/ttyS0 >/dev/ttyS0 2>&1
echo "@@BOOTED arch=$(uname -m) kernel=$(uname -r) $(grep PRETTY_NAME /etc/os-release)"
echo "@@MEM $(grep -E 'MemTotal|MemAvailable' /proc/meminfo | tr -s ' ' | tr '\n' ' ')"
echo "@@CPU_START"; dd if=/dev/zero bs=1M count=16 2>/dev/null | md5sum; echo "@@CPU_END"
if command -v python3 >/dev/null; then echo "@@PY_START"; python3 -c 'print(sum(i*i for i in range(200000)))'; echo "@@PY_END"; fi
if grep -q 'NET=1' /proc/cmdline; then
  echo "@@NET_START"
  if command -v apk >/dev/null; then apk update; RC=$?; else apt-get -q update; RC=$?; fi
  echo "@@NET_END rc=$RC"
  if [ "$RC" = 0 ] && command -v apt-get >/dev/null; then
    echo "@@APT_START"; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends curl nodejs; node -e 'console.log("node",process.version,process.arch)'; echo "@@APT_END rc=$?"
    echo "@@HTTPS $(curl -sS -o /dev/null -w '%{http_code}' https://deb.debian.org/debian/ 2>&1)"
  fi
  if [ "$RC" = 0 ] && command -v apk >/dev/null; then
    echo "@@APK_START"; apk add -q python3 nodejs; echo "@@APK_END rc=$?"; python3 --version; node -e 'console.log("node",process.version,process.arch)'
  fi
fi
echo "@@MEM2 $(grep MemAvailable /proc/meminfo | tr -s ' ')"
df -k / 2>/dev/null | tail -1
echo "@@DONE"
while :; do sh; sleep 1; done
