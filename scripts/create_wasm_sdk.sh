#!/usr/bin/env bash
# Builds the Flang and LLVM libraries that the WebAssembly tool links; used by setup_sdk.sh:
#   create_wasm_sdk.sh <directory>
# Needs Ninja. Flang takes up to 2 GB of memory for each file, so FLANG_JOBS limits how many it
# compiles at once. JOBS limits all others.
set -euo pipefail

sdk="$(realpath "$1")"
source "$(dirname "${BASH_SOURCE[0]}")/setup_emscripten.sh"

work="${ROOT_DIR}/.deps/llvm-wasm-build"
rm -rf "${work}"
mkdir -p "${work}/src"
source_name="llvm-project-${LLVM_RELEASE}.src"
curl -fL --proto '=https' --retry 3 \
  "https://github.com/llvm/llvm-project/releases/download/llvmorg-${LLVM_RELEASE}/${source_name}.tar.xz" |
  tar -xJ -C "${work}/src" --strip-components=1 "${source_name}"/{llvm,clang,mlir,flang,flang-rt,runtimes,cmake,third-party}

patch -d "${work}/src" -p1 < "${ROOT_DIR}/scripts/flang-wasm32.patch"

# Flang does not configure without Clang and MLIR, but the libraries below do not contain them.
emcmake cmake -S "${work}/src/llvm" -B "${work}/build" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="${sdk}" \
  -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" \
  -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
  -DLLVM_ENABLE_PROJECTS="clang;mlir;flang" \
  -DLLVM_TARGETS_TO_BUILD=X86 \
  -DLLVM_HOST_TRIPLE=x86_64-unknown-linux-gnu \
  -DLLVM_ENABLE_THREADS=OFF \
  -DLLVM_ENABLE_ZLIB=OFF \
  -DLLVM_ENABLE_ZSTD=OFF \
  -DLLVM_ENABLE_LIBXML2=OFF \
  -DLLVM_ENABLE_LIBEDIT=OFF \
  -DLLVM_INCLUDE_TESTS=OFF \
  -DLLVM_INCLUDE_BENCHMARKS=OFF \
  -DLLVM_INCLUDE_EXAMPLES=OFF \
  -DLLVM_INCLUDE_DOCS=OFF \
  -DLLVM_BUILD_TOOLS=OFF \
  -DCLANG_BUILD_TOOLS=OFF \
  -DFLANG_BUILD_TOOLS=OFF \
  -DLLVM_PARALLEL_LINK_JOBS=2 \
  -DFLANG_PARALLEL_COMPILE_JOBS="${FLANG_JOBS:-$(nproc)}"
cmake --build "${work}/build" -j "${JOBS:-$(nproc)}" \
  --target FortranSemantics install-llvm-headers install-flang-headers
mkdir "${sdk}/lib"
cp "${work}"/build/lib/*.a "${sdk}/lib"

# License files of everything that ends up in the tool, for scripts/package_wasm.py
licenses="${sdk}/share/licenses"
emscripten="${EMSDK_DIR}/upstream/emscripten"
find "${work}/src/flang/LICENSE.TXT" "${work}/src/llvm/LICENSE.TXT" "${work}/src/llvm/lib" \
  "${emscripten}/LICENSE" "${emscripten}/system/lib" \
  -type f \( -name 'LICENSE*' -o -name 'COPYRIGHT*' \) | while read -r path; do
  install -Dm644 "${path}" "${licenses}/$(basename "$(dirname "${path}")")/$(basename "${path}")"
done
rm -rf "${work}"
