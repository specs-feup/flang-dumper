#!/usr/bin/env bash
# Builds build-wasm/flang-dumper.{mjs,wasm}, downloading what it needs to .deps/.
#
# The intrinsic modules come from an installed Flang (see install-dependencies.sh). For another
# location, set FLANG_MODULE_DIR to the directory with iso_c_binding.mod.
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/setup_emscripten.sh"

"${ROOT_DIR}/scripts/setup_sdk.sh"
sdk="${ROOT_DIR}/.deps/wasm-sdk"
src="${ROOT_DIR}/src"
build="${ROOT_DIR}/build-wasm"
mkdir -p "${build}"

modules="${FLANG_MODULE_DIR:-/usr/lib/llvm-${LLVM_RELEASE%%.*}/include/flang}"
rm -rf "${build}/modules"
mkdir "${build}/modules"
cp "${modules}"/*.mod "${build}/modules"

# The same settings as the LLVM libraries
flags=(-std=c++17 -O2 -DNDEBUG -DFLANG_LITTLE_ENDIAN -fno-exceptions -fno-rtti -ffunction-sections -fdata-sections)
pids=()
for name in comments dump_ast wasm_main; do
  em++ "${flags[@]}" -isystem "${sdk}/include" -c "${src}/${name}.cpp" -o "${build}/${name}.o" &
  pids+=($!)
done
for pid in "${pids[@]}"; do
  wait "${pid}"
done

# INVOKE_RUN=0: the caller writes the sources to FS and then calls callMain().
# TEXTDECODER=2: the default decoder breaks the JSON if a source is not UTF-8.
# nodefs.js lets the tests read files from disk, and is only active under Node.js.
em++ -O2 "${build}"/{comments,dump_ast,wasm_main}.o "${sdk}"/lib/*.a \
  -o "${build}/flang-dumper.mjs" \
  -Wl,--gc-sections \
  -sMODULARIZE \
  -sEXPORT_ES6 \
  -sENVIRONMENT=node,web,worker \
  -sINVOKE_RUN=0 \
  -sEXIT_RUNTIME=1 \
  -sFORCE_FILESYSTEM \
  -sEXPORTED_RUNTIME_METHODS=FS,callMain \
  -sTEXTDECODER=2 \
  -lnodefs.js \
  -sALLOW_MEMORY_GROWTH \
  -sINITIAL_MEMORY=64MB \
  -sMAXIMUM_MEMORY=4GB \
  -sSTACK_SIZE=16MB \
  --pre-js "${src}/node_output.js" \
  --embed-file "${build}/modules@/usr/include/flang"
