# flang-dumper

Dumper of Flang's AST into a JSON format.

## Requirements

- LLVM/Flang **22** (the plugin is version-locked to the Flang 22 API)
- Clang/Clang++ 22
- CMake 3.20 or newer
- A C++17 compiler

The build defaults to `clang-22`/`clang++-22` when they are available and
falls back to `clang`/`clang++`. You can always override the compiler:

```sh
cmake -B build \
  -DCMAKE_C_COMPILER=/path/to/clang-22 \
  -DCMAKE_CXX_COMPILER=/path/to/clang++-22
```

## Installing dependencies

The dependency script installs the required packages on Debian/Ubuntu only.

```sh
sudo ./scripts/install-dependencies.sh
```

Use `--dry-run` to print the package-manager commands without executing them:

```sh
./scripts/install-dependencies.sh --dry-run
```

The script installs LLVM/Flang 22 and checks that the expected packages and
tools are available.

For Fedora, CentOS Stream/RHEL, and openSUSE, install or build LLVM/Flang 22
manually. Fedora and CentOS Stream currently do not package the Flang C++
headers needed to build a plugin, so a self-built LLVM is usually required
there.

### Arch Linux

Flang 22 is provided through the AUR. Install the LLVM/Flang 22 packages from
the AUR manually, then build with CMake as described below. The dependency
script intentionally does not automate Arch.
```

## Building

```sh
cmake -B build
cmake --build build --parallel
```

Or use the helper script:

```sh
./scripts/build.sh
```

By default, `build.sh` copies `DumpASTPlugin.so` to `/tmp/metafor_$USER/`.
Use `--no-copy` to skip that step:

```sh
./scripts/build.sh --no-copy
```

Extra arguments are passed to CMake; use `--` to separate them:

```sh
./scripts/build.sh -- -DLLVM_DIR=/opt/llvm/lib/cmake/llvm
```

### CMake presets

Presets are provided for common distributions and for a custom LLVM tree:

```sh
cmake --preset ubuntu
cmake --build --preset ubuntu

cmake --preset fedora
cmake --build --preset fedora

cmake --preset centos
cmake --build --preset centos

cmake --preset custom-llvm
cmake --build --preset custom-llvm
```

For the `custom-llvm` preset, set the `LLVM_DIR`, `MLIR_DIR`, `Clang_DIR`, and
`Flang_DIR` environment variables before configuring.

### Building against a self-compiled LLVM

If LLVM/Flang was built by you rather than installed by the distribution, point
CMake at the build tree or install tree:

```sh
cmake -B build \
  -DLLVM_DIR=/path/to/llvm-build/lib/cmake/llvm \
  -DMLIR_DIR=/path/to/llvm-build/lib/cmake/mlir \
  -DClang_DIR=/path/to/llvm-build/lib/cmake/clang \
  -DFlang_DIR=/path/to/llvm-build/lib/cmake/flang
```

Some distributions do not install `FlangConfig.cmake`. In that case the build
falls back to `llvm-config` and a header search. If the headers are in a
non-standard location, pass them explicitly:

```sh
cmake -B build -DFLANG_INCLUDE_DIR=/path/to/flang/include
```

## Running the plugin

```sh
flang-22 -fc1 -load ./build/DumpASTPlugin.so -plugin dump-ast file.f90
```

## WebAssembly

`scripts/build_wasm.sh` builds the dumper as a WebAssembly tool that needs no Flang installation
and runs in Node.js, browsers and workers. It prints the same as the plugin does with
`flang-22 -fc1 -fopenmp` on x86-64 Linux. Every nightly release has it, in
`flang-dumper-wasm-wasm32.tar.zst`. Keep `flang-dumper.mjs` and `flang-dumper.wasm` in the same
directory:

```js
import createDumper from "./flang-dumper.mjs";

let json = "";
const { FS, callMain } = await createDumper({ // a new instance for each run
  print: (line) => (json += line + "\n"),
  printErr: (line) => console.error(line),
});
FS.writeFile("/input.f90", "print *, 'hello'\nend\n");
const exitCode = callMain(["/input.f90"]); // 0, or 1 if Flang rejects the file
```

The only argument is the file. The tool sees Emscripten's in-memory file system, so also write the
files that it includes there. Flang's intrinsic modules, such as `iso_c_binding`, are built in.
For a file that defines modules, it writes their `.mod` files to the current directory, where it
also looks for the ones that a file uses. If Flang crashes, `callMain` throws.
`createDumper` accepts [Emscripten's options](https://emscripten.org/docs/api_reference/module.html).

The build needs the packages of `scripts/install-dependencies.sh`, for the intrinsic modules, and
downloads the rest. `scripts/setup_sdk.sh` gets the LLVM libraries from the
[build SDKs](https://github.com/specs-feup/flang-dumper/releases/tag/build-sdks) release. To update
them, change `wasm-versions.env` and open a pull request from a branch of this repository: CI
creates and publishes the new ones, which takes over an hour. To create them locally, also install
`ninja-build` and `xz-utils`. The LLVM version should be the one that the plugin is built with.

To compare the tool with the plugin, with Flang 22 and Node.js 24 installed:

```sh
test/compare_with_plugin.py build/DumpASTPlugin.so build-wasm/flang-dumper.mjs test/inputs
```

<!--
## WSL support

The Ubuntu package path uses the LLVM 22 packages from apt.llvm.org. If a
recent enough Ubuntu distribution is not available in WSL, you can follow these
steps:

- Get the [WSL image](https://releases.ubuntu.com/plucky/)
- Import the downloaded image, e.g.:
  `wsl --import "Ubuntu25.04" <install_path> ubuntu-25.04-wsl-amd64.wsl`
- You can check if it is installed with `wsl -l -v`
- Execute the distribution with `wsl -d Ubuntu25.04`
-->

# Acknowledgments

This work was supported by EU funds through the [Digital Autonomy with RISC-V in Europe (DARE)](https://dare-riscv.eu/home/) Specific Grant Agreement 1 (SGA1) Project under European High-Performance Computing Joint Undertaking (JU) under Agreement 101202459. 

This work was developed in the context of research activities conducted at [INESC TEC](https://www.inesctec.pt/en) and the [Faculty of Engineering of the University of Porto (FEUP)](https://www.up.pt/feup/en/).
