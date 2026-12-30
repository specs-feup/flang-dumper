#!/usr/bin/env bash
# Sourced by the WebAssembly scripts: installs Emscripten under .deps/ and activates it.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/wasm-versions.env"

EMSDK_DIR="${ROOT_DIR}/.deps/emsdk-${EMSCRIPTEN_VERSION}"
if [[ ! -d "${EMSDK_DIR}" ]]; then
  git clone --quiet --depth 1 --branch "${EMSCRIPTEN_VERSION}" \
    https://github.com/emscripten-core/emsdk.git "${EMSDK_DIR}"
fi
"${EMSDK_DIR}/emsdk" install "${EMSCRIPTEN_VERSION}"
"${EMSDK_DIR}/emsdk" activate "${EMSCRIPTEN_VERSION}"
# shellcheck source=/dev/null
EMSDK_QUIET=1 source "${EMSDK_DIR}/emsdk_env.sh"
