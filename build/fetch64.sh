#!/usr/bin/env bash
# Fetches the v86_64 fork's Pages build (commit 98e7110c2, built 2026-10-15) and the Alpine 3.19.9 x86_64 virt ISO.
set -euo pipefail
OUT=${1:?usage: fetch64.sh OUTDIR}
mkdir -p "$OUT/v8664" "$OUT/v86"
fetch() { curl -fsSLo "$2" "$1"; echo "$3  $2" | sha256sum -c -; }
F=https://portlandhodl.github.io/v86_64
fetch $F/build/v86_all.js "$OUT/v8664/v86_all.js" d84c4279325bc3f4084dad32f985bce60809ae7c49f780d81e63ac96f7e8947c
fetch $F/build/v86.wasm "$OUT/v8664/v86.wasm" fc9e655c68eaf8aed50ccf987897bfb211ae793832b498a6d9c6a4733618ad2b
fetch $F/bios/seabios.bin "$OUT/v86/seabios.bin" 73e3f359102e3a9982c35fce98eb7cd08f18303ac7f1ba6ebfbe6cdc1c244d98
fetch $F/bios/vgabios.bin "$OUT/v86/vgabios.bin" a4bc0d80cc3ca028c73dafa8fee396b8d054ce87ebd8abfbd31b06b437607880
fetch https://dl-cdn.alpinelinux.org/alpine/v3.19/releases/x86_64/alpine-virt-3.19.9-x86_64.iso "$OUT/alpine-virt-x86_64.iso" 5389ca9c2ed206d9c1f7a92d213668de9c1c76493faf8cb1d7680a03cf9a0513
# OpenAI Codex CLI v0.174.0 static musl builds (version requested explicitly by the lead; published 2026-12-04)
C=https://github.com/openai/codex/releases/download/rust-v0.174.0
W=$(mktemp -d); mkdir -p "$W/iso"
fetch $C/codex-x86_64-unknown-linux-musl.zst "$W/x.zst" 553b84441b8da4eb72bd490e6baeae3186e5ccfce1975e4c829de828fa0ffb6d
fetch $C/codex-aarch64-unknown-linux-musl.zst "$W/a.zst" e9efa398f0103eeb6146575f2840766e25da9a3fa6a968bd44c7cf6e69daa5c2
zstd -q -d "$W/x.zst" -o "$W/iso/codex"; zstd -q -d "$W/a.zst" -o "$W/iso/codex-aarch64"; chmod 755 "$W/iso/"*
file "$W/iso/"*; ls -l "$W/iso"
genisoimage -quiet -R -o "$OUT/codex.iso" "$W/iso"
ls -l "$OUT" "$OUT/v8664"
echo "v8664_wasm_bytes=$(stat -c %s "$OUT/v8664/v86.wasm") v8664_js_bytes=$(stat -c %s "$OUT/v8664/v86_all.js") iso_bytes=$(stat -c %s "$OUT/alpine-virt-x86_64.iso") wasm_gz=$(gzip -9c "$OUT/v8664/v86.wasm" | wc -c) codex_x86_64_bytes=$(stat -c %s "$W/iso/codex")"
