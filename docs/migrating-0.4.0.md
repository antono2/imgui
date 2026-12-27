# Migrating the docking bindings to 0.4.0

`antono2.imgui` 0.4.0 upgrades Dear ImGui docking from 1.92.9b to 1.93.1.
The package keeps the same V import path and changes both the source API and the
native ABI. This guide covers the docking package. The standard branch has its
own [migration guide](https://github.com/antono2/imgui/blob/standard/docs/migrating-1.93.md).

## Rebuild the application and its native library

1. Update the ImGui dependency and any lock or checkout that selects the bindings.
   Applications that need more migration time can keep using
   `antono2.imgui@v0.3.2` with its matching native library.
2. From the 0.4.0 module checkout, run `v run build_vimgui.vsh` with your usual
   linkage and GLFW options. The release tree includes the generated V bindings.
3. Recompile the application and any native consumers using the headers and
   library from that checkout. Replace bundled DLLs, shared libraries or static
   archives along with the rebuilt application. Clear any application build
   cache that retains the earlier headers or library.

The native library filenames stay the same. Old binaries can fail to load when
an export has disappeared. Calls can also fail at runtime when an export keeps
its name with a different signature. On the tested 64-bit targets,
`ImDrawList` grew from 224 to 248 bytes and `ImGuiStyle` from 1,368 to 1,380 bytes.

## Drawing calls

- Line, circle, Bézier and other draw-list wrappers in `imgui` and
  `imgui.implot` take updated arguments. Check each call against the new
  signature; several primitives now take an explicit `ImDrawFlags` argument.
- Use `stroke_legacy` on migrated drawing calls that depended on the old pixel
  alignment and radius adjustment. Use `none` for the new default behavior.
  Closed paths use inside strokes by default.
- `ImDrawListFlags` and `ImDrawListFlags_` are replaced by `ImDrawFlags` and
  `ImDrawFlags_`. Convert old flags by name. Common replacements include
  `aa_lines`, `aa_fill`, `use_vtx_offset`, and `text_no_pixel_snap`.
  Corner flags use shorter names such as `round_all` and `round_top_left`.

```v
flags := imgui.ImDrawFlags(imgui.ImDrawFlags_.stroke_legacy)
imgui.im_draw_list_add_line(draw_list, start, end, color, thickness, flags)
imgui.im_draw_list_add_circle(draw_list, center, radius, color, segments, thickness, flags)
```

## Text, fonts and style

- Move the width argument of `text_filter_draw` to a preceding
  `imgui.set_next_item_width(width)` call. Call `text_filter_draw(filter, label)`
  or use `text_filter_draw_with_hint` for a placeholder.
- Use `im_font_add_remap_codepoint` in place of `im_font_add_remap_char`.
  Migrate direct uses of the removed standalone `TextRange` helpers to
  application-owned text ranges.
- The new line renderer uses textures. `AntiAliasedLineEnds` controls
  anti-aliasing at line ends. `CurveTessellationMaxError` is in pixels, so
  convert a customized old `CurveTessellationTol` with its square root.
- Use the structures and array lengths from the new bindings. The numbered
  `BindingFixedArray` aliases are generated and can refer to different types
  after a regeneration.

Review the signatures used by your application and rerun its rendering and
input tests after rebuilding. [ImGui 1.93 drawing API notes](https://github.com/ocornut/imgui/issues/9504)
