# Mobile backends (Vulkan / Metal)

These profiles reuse the Dear ImGui backends pinned in `cimgui/imgui`. They do
not regenerate `imgui.v` or `implot.v` and do not add mobile sources to desktop
builds. The native library includes ImPlot, as desktop builds do.

## Build profiles

Initialize the submodules first (`git submodule update --init --recursive`).
Android requires NDK r27c and Vulkan-capable API 24 or newer:

```sh
./build_vimgui.vsh --profile android-vulkan --linkage shared \
  --android-abi armeabi-v7a --android-api 24 --ndk "$ANDROID_NDK_HOME" \
  --freetype bundled
```

`arm64-v8a` and `x86_64` are also supported. The corresponding output is
`lib/android-vulkan/<abi>/freetype/libvimgui_std.so`. Omit `--freetype bundled`
for a build using stb_truetype; it goes in `lib/android-vulkan/<abi>/`.

On macOS with Xcode installed:

```sh
./build_vimgui.vsh --profile apple-metal --apple-sdk macosx \
  --apple-arch arm64 --freetype bundled
./build_vimgui.vsh --profile apple-metal --apple-sdk iphonesimulator \
  --apple-arch arm64 --freetype bundled
./build_vimgui.vsh --profile apple-metal --apple-sdk iphoneos \
  --apple-arch arm64 --freetype bundled
```

The output is `lib/apple-metal/<sdk>/<arch>[/freetype]/libvimgui_std.dylib`.
Device builds use the iPhoneOS SDK and do not require signing until embedded
in an app. Simulator builds are separate for `arm64` and `x86_64`. For macOS
Metal in V, select `-d imgui_metal`; ordinary macOS builds remain GLFW/Vulkan.
For the FreeType output, also compile the V app with `-d use_freetype`. For an
iOS device V build, select `-d imgui_ios_device`; otherwise iOS selects the
simulator library for the target architecture.
`--linkage static` produces `libvimgui_std.a` in the same profile directory; select
it from V with `-d imgui_static`. Bundled FreeType also produces a separate
`libfreetype.a`, selected automatically by the V linker flags.

`IMGUI_ENABLE_FREETYPE` makes the pinned FreeType loader the default. The
stb_truetype implementation remains compiled because this repository's
generated cimgui bridge still exports its loader function; apps using the
FreeType profile do not need to select stb. The
`impl_mobile.set_ui_scale(scale)` helper scales both `FontScaleMain` and all
widget sizes from a baseline style, without accumulating rounding error. Call
it after theme customization and before the first frame. Call
`impl_mobile.reset_style_baseline()` after a theme change or new context, then
set the scale again. On Android, the upstream backend reports display size in
physical pixels, so scale typically derives from the device density or user
zoom. On iOS, supply UIKit point dimensions and the point-to-pixel factor to
`impl_ios.new_frame`; keep `set_ui_scale` at `1.0` for normal UIKit-sized
controls, or use it for an additional user zoom. Do not apply screen scale to
both the style and `DisplayFramebufferScale`.

## Android host lifecycle

The app owns `ANativeWindow`, the Vulkan instance/device/swapchain/render pass
and its `NativeActivity` or Java Activity. This module owns neither the app loop
nor a Vulkan surface. The V-facing platform module is `imgui.impl_android`;
the existing `imgui.impl_vulkan` renderer remains unchanged.

1. Create an ImGui context. Set the style and call
   `impl_mobile.set_ui_scale(density_scale)`.
2. On window creation, call `impl_android.init(native_window)`. Initialize
   Vulkan and call `impl_vulkan.load_functions(...)` before any other Vulkan
   backend function, then `impl_vulkan.vkinit(...)` with the application's
   Vulkan objects and render-pass configuration.
   To enable copy/paste, also call
   `impl_android.set_clipboard_context(java_vm, android_context)` after `init`.
   Pass `ANativeActivity.vm` and `ANativeActivity.clazz` for a NativeActivity,
   or the equivalent `JavaVM*` and Activity/Context `jobject` for another host.
   Call it on the ImGui thread while the context object is valid. The bridge
   uses Android's `ClipboardManager`, converts UTF-16 to ordinary UTF-8 and
   releases its JNI global references in `shutdown()`. Without this optional
   call, the upstream Android backend's clipboard remains unavailable.
3. Send each `AInputEvent` to `impl_android.handle_input_event(event)`. The
   upstream backend maps mouse, pen, keyboard and wheel events. This wrapper
   tracks touchscreen pointer IDs and maps a stable primary finger to ImGui's
   single mouse pointer; it promotes another active finger if the primary
   lifts. It does not expose independent simultaneous ImGui pointers. The
   wrapper also maps the first Android gamepad's face/shoulder/menu buttons,
   D-pad, sticks and triggers to ImGui navigation input. Set
   `ImGuiConfigFlags_NavEnableGamepad` in the application if desired. Call
   `impl_android.clear_gamepad()` when focus is lost, and report Android
   `InputManager.InputDeviceListener.onInputDeviceRemoved(id)` through
   `impl_android.gamepad_disconnected(id)` to release held inputs. The sample
   host does both. Only one navigation controller is active at a time.
4. Each drawable frame: call `impl_vulkan.new_frame()`,
   `impl_android.new_frame()`, `imgui.new_frame()`, build UI,
   `imgui.render()` and `impl_vulkan.render_draw_data(imgui.get_draw_data(),
   command_buffer, ...)` inside an active Vulkan render pass. Submit and
   present with the host application's Vulkan code.
5. If `impl_android.wants_text_input()` changes, call
   `ImGuiInputView.setKeyboardVisible(...)` on Android's UI thread. Include
   `android/java/io/antono2/imgui/ImGuiInputView.java` in the app and attach it
   to the Activity's view hierarchy. For selection-aware editing, give each
   `InputText` widget the `callback_always` flag and call
   `impl_android.apply_text_edit(mut data)` from its V callback. This opts in
   to a stateful Java `InputConnection`: the Java side keeps text and selection
   in UTF-16; the callback applies the latest edit and publishes ImGui's text
   and UTF-8-byte selection back to Java. Changes made with ImGui's pointer or
   hardware keys become visible to the IME. The helper returns whether it
   applied a pending Java edit. Without the callback, the Java view retains
   the earlier committed-text and basic-key fallback. Applications with their
   own `InputConnection` may instead call `impl_android.text_utf8(...)` on the
   render thread. Preedit is displayed as plain text; inline underlining,
   candidate geometry and rich marked-text ranges are not implemented.
   The OS can hide the keyboard with Back while `WantTextInput` remains true;
   re-request it when the user taps the still-active field, as the sample host
   does, rather than relying only on `WantTextInput` transitions.
6. Wait for in-flight Vulkan work, then shut down the Vulkan renderer, call
   `impl_android.shutdown()` and destroy the ImGui context. Reinitialize the
   Android backend if the native window is replaced.

Do not drive the soft keyboard with `igIsItemActive()`; the relevant intent is
`ImGuiIO.WantTextInput`, which is exposed as `wants_text_input()`.

### Installable Android Vulkan sample

`examples/android_vulkan` is a small NativeActivity host for integration
testing. Its C++ part owns the Vulkan surface/swapchain and forwards input to
the same Android wrapper exposed to V; `examples/android_vulkan/ui.v` builds
the widgets through this repository's public V bindings. The V UI is compiled
as `libvimgui_android_ui.so` and loaded by the host, so the sample exercises
the actual V API on screen. The renderer remains upstream's Vulkan backend;
the C++ lifecycle host is not an alternative V API. The app includes the Java
`ImGuiInputView` and a tiny `NativeActivity` subclass that switches keyboard
visibility on the UI thread. It loads the vendored Roboto TTF asset, uses the
FreeType profile and has a UI zoom slider that scales fonts and widget sizes
together. Its Text field uses the selection-aware callback and displays active
ImGui cursor and selection offsets in UTF-8 bytes. The Android
`InputConnection` synchronizes text and selection; composing text appears
without underline or marked-range styling. The sample's Copy text and Read
clipboard buttons exercise the optional Android clipboard bridge; the last
read value remains visible as a preview until the next read or Clear preview.

With the Android SDK (including build-tools and a platform), NDK, JDK and a
connected Vulkan-capable tablet:

```sh
export ANDROID_SDK_ROOT=/path/to/android-sdk
export ANDROID_NDK_HOME="$ANDROID_SDK_ROOT/ndk/27.3.13750724"
v run scripts/run_android_demo.vsh
```

The script selects the device ABI, builds the native host and V UI, packages,
debug-signs, installs and launches `io.antono2.vimgui.demo`. It requires `v`
on `PATH` (or `V_BIN` pointing to it). Set `ANDROID_SERIAL` if multiple devices
are connected. To package without installing or launching, set `ANDROID_ABI`
and pass `--build-only`.
Tap the button, enter committed text, change UI zoom, rotate the tablet and
background/resume the app. `adb logcat -s vimgui-android-demo:I` reports
initialization, swapchain recreation, tap counts and keyboard visibility.

Use `v run scripts/run_android_accessible.vsh --build-only` with the same SDK
and ABI settings to package the native accessibility fixture. To build, install
and exercise it on the selected device, run
`v run scripts/test_android_accessible.vsh`. Set `VIMGUI_ANDROID_BUILD_DIR` to
choose a build directory and keep the instrumentation log with its APK.

## iOS and macOS Metal lifecycle

`imgui.impl_metal` accepts borrowed opaque Objective-C pointers so V does not
need to model Metal protocols. The app owns its `MTKView` or `CAMetalLayer`,
`id<MTLDevice>`, command queue/buffer, current drawable, render-pass
descriptor and render-command encoder. For iOS, use `imgui.impl_ios` for
minimal platform IO. For macOS, use `imgui.impl_osx`, which forwards to
upstream's Cocoa backend.

1. Create an ImGui context, apply style/scale, initialize `impl_ios.init_platform()` or
   `impl_osx.init(ns_view)`, then call `impl_metal.init(device)`.
2. For each drawable frame, obtain a valid render-pass descriptor and command
   buffer. Call `impl_metal.new_frame(render_pass_descriptor)`, then
   `impl_ios.new_frame(width_points, height_points, framebuffer_scale,
   delta_seconds)` or `impl_osx.new_frame(ns_view)`, then `imgui.new_frame()`.
3. Build the UI and call `imgui.render()`. Create an active Metal render-command
   encoder from the pass descriptor, call
   `impl_metal.render_draw_data(imgui.get_draw_data(), command_buffer,
   render_command_encoder)`, end encoding, present the drawable and commit.
4. On iOS, forward UITouch identity and position in points to
   `impl_ios.touch(id, x, y, down)`. The first active touch is mapped to
   ImGui's primary pointer, with another active touch promoted when it ends.
   Forward hardware keys through `impl_ios.key(...)`
   and committed UTF-8 text through `impl_ios.text_utf8(...)`. Use
   `impl_ios.wants_text_input()` to show or hide a UIKit text responder. The
   optional `impl_ios.text_view_create(parent_view)` attaches a transparent
   UIKit `UITextView`. For each active `InputText`, call
   `impl_ios.text_view_apply_edit(text_view, mut callback_data)` from a
   `CallbackAlways` callback, then call `text_view_set_visible(text_view,
   impl_ios.wants_text_input())` after rendering. UIKit owns marked text and
   selection in UTF-16 units; the bridge converts to ImGui UTF-8 offsets.
   `text_view_marked_range` exposes the preedit range and `text_view_set_anchor`
   places the invisible responder near the active field. On a failed
   visibility call or nonzero `text_view_error`, destroy it and use the basic
   responder below. Oversized text is rejected instead of silently truncated.
   Call these methods on the UIKit thread and destroy the handle before its
   parent view. Candidate positioning, marked-text styling and real-world
   IME behavior remain unverified on Apple hardware.

   `impl_ios.keyboard_create(parent_view)` attaches a small `UIKeyInput`
   fallback responder to an app-owned `UIView`; call
   `impl_ios.keyboard_set_visible(keyboard, impl_ios.wants_text_input())` after
   each rendered frame and `impl_ios.keyboard_destroy(keyboard)` before the
   parent view is destroyed. The caller owns the opaque handle and must make
   all three calls on the UIKit thread. It feeds committed text and Backspace
   into ImGui without requiring V to bind UIKit types directly. `UIKeyInput`
   supports only simple text entry, not marked-text composition or selection.
   Clipboard reads and writes use `UIPasteboard` and should occur on the main
   thread. `impl_ios.new_frame` also polls the first
   connected `GCExtendedGamepad`, maps its controls to ImGui navigation and
   clears held inputs on disconnect. Set `ImGuiConfigFlags_NavEnableGamepad`
   to enable navigation; the sample app does this. Call `new_frame` on the
   UIKit thread that owns the ImGui context.
5. Ensure command buffers using ImGui resources are complete, call
   `impl_metal.shutdown()`, then the platform shutdown, then destroy the ImGui
   context.

The Metal wrapper and upstream renderer are compiled as Objective-C++ with
ARC. Android never compiles them; Apple never compiles the Android backend.
The macOS build also compiles upstream `imgui_impl_osx.mm`. Both Apple builds
link `GameController`; the iOS build does not pull in AppKit/Cocoa.

`examples/ios_metal` is a minimal UIKit/`MTKView` host. It creates the Metal
device, render pass, command buffer and encoder, and uses the same iOS/Metal
wrappers exposed to V. It renders independently movable `Controls` and
`Workspace` ImGui windows within one `MTKView`, without native UIKit scenes or
Dear ImGui platform viewports. V applications use the same pattern: call
`imgui.begin(...)` / `imgui.end()` for each window between one
`imgui.new_frame()` and `imgui.render()`, then submit the combined draw data
through `impl_metal` once. The sample can be built for iOS Simulator or
iPhoneOS without signing; installing on a physical device requires the host
app's normal signing setup. Simulator success does not establish hardware IME
or GPU behavior.

The Android sample is an integration host, not a reusable application shell;
the Vulkan/NativeActivity host remains C++ while the ImGui widgets are written
in V. Android uses upstream's platform backend plus this repository's
touch, gamepad, IME and optional clipboard extensions.
The on-screen iOS sample demonstrates rendering, touch, UITextView-backed
composition and a basic-keyboard fallback. The iOS layer handles one primary
touch. Hosts must choose a sufficient `InputText` buffer, check bridge errors
and present any desired marked-text styling.

## Testing on a device

On a connected Android device, `vimgui_android_device_probe` tests
context/scaling and physical-device discovery;
`vimgui_vulkan_offscreen_probe` submits an ImGui frame to the GPU. The
installable sample exercises an on-screen Vulkan swapchain, touch, rotation,
background/resume and committed IME input. iOS Simulator tests cannot replace
validation of real Apple hardware, keyboard languages, candidate placement
or GPU behavior. The CI matrix is documented in [Maintaining](../MAINTAINING.md).

On macOS with an iPhone Simulator runtime installed, run
`v run scripts/run_ios_simulator_smoke.vsh build/ci-apple/vimgui_ios_demo.app`
against the Simulator build. It signs and installs the sample, then checks
keyboard input, text composition, and overflow fallback through Metal.

For the connected-device checks, set `ANDROID_NDK_HOME` and run
`v run scripts/run_android_probes.vsh`. It builds for the device's reported ABI,
stages the two probes and `libvimgui_std.so` under
`/data/local/tmp/io.antono2.vimgui.probe`, runs both, and removes the staged files.
Set `ANDROID_SERIAL` when more than one device is connected. Use
`ANDROID_ABI` and `--build-only` to cross-build without a connected device.
Use `VIMGUI_ANDROID_BUILD_DIR` to choose a build directory.

## Application forms and touch scrolling

The `appui` wrapper exposes responsive column rows through `begin_columns`,
`next_column` and `end_columns`. A zero trailing width gives two equally sized
field columns; a positive trailing width reserves a compact action column.
Below the required widths, controls stack vertically. `next_column(true)` aligns
an action with the preceding input box, including a wrapped label above it.
Use current text scale when choosing the minimum field width. Logical
accessibility identities stay unchanged when the row switches layout.

Touch dragging from empty space scrolls the hovered application window or
panel when content exceeds its height. Buttons, editable fields and scrollbars
retain their own gestures; list content also supports its existing drag scroll.
Back controls include a native arrow without relying on a font's arrow glyph.

### External V example UI

The Android demo packaging script can reuse its native host with a consumer's V
UI and manifest:

```sh
VIMGUI_ANDROID_UI_SOURCE=/absolute/path/to/ui.v \
VIMGUI_ANDROID_MANIFEST=/absolute/path/to/AndroidManifest.xml \
ANDROID_ABI=arm64-v8a v run scripts/run_android_demo.vsh --build-only
```

A source directory is also accepted. The UI must export
`vimgui_android_demo_draw_ui` with the same borrowed arguments as
`examples/android_vulkan/ui.v`. Return true when its zoom argument changes so
the host can update the style scale. The custom manifest can use a distinct
package ID, but must name `io.antono2.vimgui.demo.ImGuiActivity` and the
`vimgui_android_demo` native library. Keep the sample's Vulkan requirement and
minimum API. Run mode reads the launcher component from the packaged APK.
Omitting both variables retains the built-in sample.

The callback's final width/height arguments describe the current usable content
area, rather than the full Vulkan surface. Place the GUI at
`imgui.get_main_viewport().WorkPos` and size it to these dimensions on every
frame. NativeActivity's content rectangle updates this area when visible system
bars, the keyboard or orientation change; hardware-button devices need no
fixed navigation padding. Rendering and touch input retain surface coordinates.
The host also forwards these insets to the optional application layer.


To publish native accessibility semantics from an external `appui` UI, also set
`VIMGUI_ANDROID_APPLICATION_UI=1`. The script builds the native Android
accessibility bridge, enables `VIMGUI_APPLICATION_UI` and
`VIMGUI_ANDROID_EXTERNAL_ACCESSIBILITY` and passes `-d appui_embedded -d
release_accessibility` to V. It uses the Android SDK/NDK and Java toolchain.
The native host owns `appui.initialize`/`shutdown`, accessibility attachment,
selection-aware IME forwarding and safe-area updates. The callback calls
`appui.begin_frame`/`end_frame` and draws labelled controls with stable IDs. Raw
ImGui widgets still require explicit semantics; enabling the adapter alone does
not make them accessible. If the callback manages its own `appui.theme`, return
false so the host does not overwrite its contrast and touch settings.

## Installing prebuilt examples

Users do not need V, CMake, an Android SDK or additional application
libraries to run the release downloads. The companion
[v_imgui_examples releases](https://github.com/antono2/v_imgui_examples/releases)
include the desktop gallery, ImPlot dashboard, GLFW/Vulkan sample and Android
touch/text app. The gallery and Android app integrate the accessibility controls
in their normal release builds. Follow the companion
[installation guide](https://github.com/antono2/v_imgui_examples/blob/master/docs/installing-releases.md)
for desktop extraction and Android installation outside a Play Store.
Android APKs include their libraries and fonts. A supported OS and Vulkan-capable
graphics driver are still required. iOS remains a source integration sample;
there is no installable iOS release until signing and device testing are covered.
