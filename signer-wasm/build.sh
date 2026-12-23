#!/usr/bin/env bash
# Builds the /signer page's WebAssembly: zsign (the same commit and patches the Quill app
# uses) linked with OpenSSL. Output: website/signer/zsign.js and zsign.wasm.
#
# Needs an activated Emscripten SDK (emcc on PATH), git, perl and make.
# Built with Emscripten 7.0.5.
set -euo pipefail

ZSIGN_COMMIT=c4ba9da4283031c07efa03bce42c4b8602d22e73   # the Zsign submodule
OPENSSL_TAG=openssl-3.5.4

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${WORK:-$ROOT/signer-wasm/.work}"
OUT="$ROOT/website/signer"
mkdir -p "$WORK" "$OUT"

[ -d "$WORK/zsign" ] || git clone -q https://github.com/khcrysalis/Zsign-Package "$WORK/zsign"
git -C "$WORK/zsign" checkout -qf "$ZSIGN_COMMIT"
# keep-profile.patch: a signed IPA installed outside Quill needs embedded.mobileprovision,
# which this zsign fork otherwise writes and then deletes again. It also keeps the profile
# out of frameworks: only the app and its extensions get one.
for p in "$ROOT"/patches/zsign-*.patch "$ROOT"/signer-wasm/keep-profile.patch; do git -C "$WORK/zsign" apply "$p"; done

[ -d "$WORK/openssl" ] || git clone -q --depth 1 --branch "$OPENSSL_TAG" https://github.com/openssl/openssl "$WORK/openssl"
if [ ! -f "$WORK/openssl/libcrypto.a" ]; then
  (
    cd "$WORK/openssl"
    # no-module keeps the legacy provider inside libcrypto; older .p12 files need it.
    CC=emcc AR=emar RANLIB=emranlib ./Configure linux-generic32 \
      no-asm no-threads no-shared no-module no-dso no-tests no-apps no-docs no-sock \
      no-afalgeng no-ui-console enable-legacy -O3
    make -j"$(nproc)" build_libs
  )
fi

SRC="$WORK/zsign/src"
OBJ="$WORK/obj"
rm -rf "$OBJ" && mkdir -p "$OBJ"
INCLUDES="-I$SRC -I$SRC/common -I$SRC/third-party/zlib -I$WORK/openssl/include"
for f in "$SRC"/*.cpp "$SRC"/common/*.cpp; do
  em++ -std=c++11 -O3 -fexceptions -include ctime $INCLUDES -c "$f" -o "$OBJ/$(basename "${f%.cpp}").o"
done
for f in "$SRC"/third-party/zlib/*.c "$SRC"/third-party/minizip/{ioapi,zip,unzip}.c; do
  emcc -O3 -I"$SRC/third-party/zlib" -c "$f" -o "$OBJ/c_$(basename "${f%.c}").o"
done

em++ -O3 -fexceptions "$OBJ"/*.o "$WORK/openssl/libcrypto.a" -o "$OUT/zsign.js" \
  -sMODULARIZE -sEXPORT_NAME=createZsign -sENVIRONMENT=web,worker,node \
  -sALLOW_MEMORY_GROWTH -sMAXIMUM_MEMORY=4GB -sINITIAL_MEMORY=64MB -sSTACK_SIZE=5MB \
  -lworkerfs.js -sFORCE_FILESYSTEM -sEXPORTED_RUNTIME_METHODS=FS,WORKERFS,callMain -sINVOKE_RUN=0 -sEXIT_RUNTIME=0
ls -l "$OUT"/zsign.js "$OUT"/zsign.wasm
