# Dear ImGui 1.93 standard bindings

`v0.4.0-standard` updates the **standard** variant to Dear ImGui 1.93.0.
The update changes both the source API and the native ABI. The docking package
`v0.4.0` uses Dear ImGui 1.93.1 and has its own
[migration guide](https://github.com/antono2/imgui/blob/master/docs/migrating-0.4.0.md).
Use generated bindings and a native library built from the same variant.

For the current standard branch, follow the [installation instructions](../README.md#install)
and import `antono2.imgui_std as imgui`. The historical `v0.4.0-standard` tag
used `antono2.imgui` and `libvimgui`. Rebuild the application with the native
library from the same checkout.

Notable source changes include:

- `ImDrawListFlags`/`ImDrawListFlags_` are replaced by the new draw flags API.
- Draw-list methods such as `im_draw_list_add_line` and
  `im_draw_list_add_circle` gain an explicit flags argument. Review the new
  signature and desired stroke/cap/join behavior rather than copying old bits.
- `Style.AntiAliasedLinesUseTex` is removed because the new line renderer
  always uses textures. `AntiAliasedLineEnds` controls line-ending anti-aliasing;
  it is not a replacement texture toggle.
- `CurveTessellationTol` used squared-pixel units; `CurveTessellationMaxError`
  uses pixels. Convert a customized old threshold with `sqrt(old_threshold)`
  rather than copying the old value unchanged.
- Font remapping uses `im_font_add_remap_codepoint` instead of
  `im_font_add_remap_char`.
- Text-filter, draw-list and other generated structures have changed layouts.
  Treat fixed-array helper aliases as generated implementation details.

These are highlights, not a complete API diff. Compare `imgui.v`,
`implot/implot.v` and the bundled upstream changelog for APIs your project uses.
Update the generator/normalizer when a binding fix is needed; never patch
generated declarations independently of their matching C API.

After changing imports, rebuild and validate any widget, frame and backend calls
your application uses. `v_vulkan_video --imgui-demo` exercises actual UI rendering
and input over hardware video playback; the examples cover GLFW/Vulkan,
widgets, native application UI and ImPlot. Docking and platform-viewports
helpers remain safe no-ops on the standard variant.
