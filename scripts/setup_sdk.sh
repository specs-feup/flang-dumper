#!/usr/bin/env bash
# Puts the LLVM libraries for the WebAssembly build in .deps/wasm-sdk:
#   setup_sdk.sh [--publish]
#
# They come from the build-sdks release. If it does not have them yet, this creates them with
# create_wasm_sdk.sh. The file name has the LLVM version and a hash of the other settings, so
# changing any of them gives a new file and never replaces one.
#
# --publish only makes sure that the release has the SDK. CI runs it before the build.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
source wasm-versions.env

publish="${1:-}"
settings="${EMSCRIPTEN_VERSION} $(grep -v '^ *#' scripts/create_wasm_sdk.sh) $(<scripts/flang-wasm32.patch)"
name="wasm-sdk-llvm-${LLVM_RELEASE}-$(sha256sum <<< "${settings}" | cut -c1-8)"
repo="specs-feup/flang-dumper"
url="https://github.com/${repo}/releases/download/build-sdks/${name}.tar.zst"
dir=".deps/wasm-sdk"

if [[ -z "${publish}" && -f "${dir}/name.txt" && "$(<"${dir}/name.txt")" == "${name}" ]]; then
  exit 0
fi

# Tries again for a minute, also after a 404: GitHub can return one for a file uploaded just before
http_status() {
  curl -fsIL --proto '=https' --retry 4 --retry-delay 15 --retry-all-errors -o /dev/null -w '%{http_code}' "${url}" || true
}
status="$(http_status)"
if [[ -n "${publish}" && "${status}" == 200 ]]; then
  echo "${name} is already published"
  exit 0
fi

rm -rf "${dir}"
mkdir -p "${dir}"
case "${status}" in
  200) curl -fL --proto '=https' --retry 3 "${url}" | tar -I zstd -x -C "${dir}" ;;
  404)
    echo "Creating ${name}"
    scripts/create_wasm_sdk.sh "${dir}"
    ;;
  *)
    echo "Cannot check ${url}: HTTP status ${status}" >&2
    exit 1
    ;;
esac

if [[ -n "${publish}" ]]; then
  tar -C "${dir}" --owner=0 --group=0 --numeric-owner -cf - . | zstd -19 -T0 -qfo ".deps/${name}.tar.zst"
  # Not a prerelease or the latest release, which would hide the plugin releases
  gh release view build-sdks --repo "${repo}" > /dev/null 2>&1 ||
    gh release create build-sdks --repo "${repo}" --title "Build SDKs" --latest=false \
      --notes "Libraries for the WebAssembly build, created by scripts/setup_sdk.sh."
  # Another run may have published the same SDK in the meantime
  gh release upload build-sdks ".deps/${name}.tar.zst" --repo "${repo}" || [[ "$(http_status)" == 200 ]]
fi
echo "${name}" > "${dir}/name.txt"
