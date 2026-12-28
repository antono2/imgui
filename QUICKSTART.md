# Quick start

The generated V bindings are already committed. Most users can prepare the
checkout on Linux or macOS with `./setup.vsh`, or on Windows with
`v run setup.vsh`. They only need to build
the native Dear ImGui/ImPlot library; LuaJIT and the binding generator are not
required.

Use V 0.5.3 or a current compiler built from the official `vlang/v` repository.
The tagged V 0.5.2 release lacks process APIs used by these scripts. The exact V and
bootstrap revisions tested on Linux, macOS and Windows are recorded in
[the tooling workflow](.github/workflows/portable-tooling.yml).

## Ubuntu and Debian

Install [V](https://github.com/vlang/v), then clone and run the included setup
check:

```sh
git clone --recursive https://github.com/antono2/imgui
cd imgui
./setup.vsh --check
```

On Ubuntu or Debian, the script can install missing system and V module
dependencies:

```sh
./setup.vsh --install
```

Build the shared native library and launch the pinned GLFW/Vulkan example:

```sh
./scripts/run_demo.vsh
```

The demo runner downloads the tested `antono2/v_imgui_examples` revision into
the ignored `build/` directory. It installs the pinned V dependencies through
VPM and resolves `antono2.imgui` to this checkout, including when the clone has
a custom directory name. The build directory holds a local module link (a
junction on Windows); existing installed ImGui copies are not replaced. It does
not regenerate these bindings. The demo builds with the selected V compiler.
The Linux CI runs the GLFW/Vulkan demo with V 0.5.3.

## Fedora

Install `gcc-c++`, `cmake`, `git`, `glfw-devel`, `vulkan-loader-devel`,
`vulkan-headers`, `volk-devel`, `vulkan-tools` and `pkgconf-pkg-config`.
Install the two V dependencies and then use the same build and demo commands:

```sh
# Install the release-pinned dependencies from this checkout's v.mod.
v install
./build_vimgui.vsh --linkage shared --glfw system
./scripts/run_demo.vsh
```

## Windows 10/11 x64

To run the prebuilt Windows demo, extract the whole ZIP and keep the two
DLLs beside `v_imgui_demo.exe`. The demo also needs a Vulkan-capable driver
and the [Microsoft Visual C++ v14 x64 Redistributable](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist).
The ZIP does not include `VCRUNTIME140.dll` or `VCRUNTIME140_1.dll`.

### Build from source

Install Git, CMake, Visual Studio Build Tools with C++ and the Vulkan SDK.
From ordinary 64-bit PowerShell in the checkout, run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup_windows.ps1
```

Setup discovers Visual Studio x64 tools and uses V from PATH. It installs
isolated modules, downloads GLFW 3.4 through CMake, and builds the tested demo.
If V is missing, setup builds and caches the tested compiler. If your installed
V is incompatible, try `v up` or run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup_windows.ps1 -TestedV
```

| Option | Effect |
| --- | --- |
| `-Run` | Launch the demo after building. |
| `-Check` | Check native prerequisites without creating a compiler cache. |
| `-PrepareOnly` | Prepare the compiler without building the demo. |
| `-TestedV` | Build or reuse the tested compiler from the cache. |
| `-CacheDirectory PATH` | Select a compiler-cache location. |

Existing checkouts
with local changes or wrong revisions are rejected rather than reset. Native
GPU rendering still requires a Vulkan-capable driver and desktop session.

After building, check rendering and clean shutdown with a bounded 60-frame run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\smoke_windows_demo.ps1
```

If your shell already has V, use `v run scripts/smoke_windows_demo.vsh`
directly. Run it with `--help` for the demo directory, frame count, and
timeout options. The smoke check saves stdout and stderr beside the demo.

Windows CI uses a software Vulkan driver for this smoke test; it does not
establish support for every physical GPU.

For an already configured developer shell, the existing commands remain useful:

```powershell
v run scripts/check_prerequisites.vsh --glfw bundled
v run scripts/run_demo.vsh
```

The required compiler
support landed upstream through
[`vlang/v#28368`](https://github.com/vlang/v/pull/28368), so use a current
compiler from the official `vlang/v` master branch until that change reaches a
tagged V release; a custom fork is no longer required. The PowerShell bootstrap
selects the tested revision recorded in `compatibility.json`.

## Build choices

The default is a shared library using system GLFW:

```sh
./build_vimgui.vsh --linkage shared --glfw system
```

A static library requires the matching V definition in consuming programs:

```sh
./build_vimgui.vsh --linkage static --glfw system
v -d imgui_static run your_app.v
```

For a reproducible bundled GLFW build:

```sh
./build_vimgui.vsh --linkage shared --glfw bundled --glfw-version 3.4
```

For a desktop example in a subdirectory of an existing checkout, the shared
`scripts/run_demo.vsh` accepts `--demo-directory` for the checkout root and
`--demo-source` for the V source directory. A supplied checkout is used as-is;
omitting `--demo-source` compiles its root. `--native-only` builds just the
native library. On Windows, prefix the build commands above with `v run`
instead of `./`.
