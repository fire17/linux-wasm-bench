# linux-wasm-bench

Throwaway measurement repo: boots Linux guests in browser emulators inside GitHub Actions
(headless Chromium + WebKit via Playwright) and records download size, boot time, a small CPU
test and package-manager networking through a local Wisp relay.

- v86 (32-bit x86): Alpine 3.24 i686 (initrd) and Debian 13 "trixie" i386 (ext2 disk).
- JSLinux (x86_64): Alpine x86_64 from bellard.org, for a 64-bit comparison.

Results are in the workflow run logs and the `results` artifact.
