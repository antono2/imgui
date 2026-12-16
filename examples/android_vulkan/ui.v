// Exports the V touch, text and clipboard demo UI to the Android native host.
module main

import antono2.imgui_std as imgui
import antono2.imgui_std.impl_android

struct TextSelection {
mut:
	cursor int
	start  int
	end    int
}

fn observe_text_selection(mut data imgui.InputTextCallbackData) i32 {
	impl_android.apply_text_edit(mut data)
	unsafe {
		selection := &TextSelection(data.UserData)
		selection.cursor = data.CursorPos
		selection.start = data.SelectionStart
		selection.end = data.SelectionEnd
	}
	return 0
}

// The native Android host owns the Vulkan swapchain and ImGui frame. This
// exported function keeps the example's actual widget construction in V.
// Its arguments are borrowed for this call and stay owned by the host.
@[export: 'vimgui_android_demo_draw_ui']
fn draw_ui(zoom &f32, tap_count &int, text &char, text_capacity int, clipboard_preview &char, clipboard_capacity int, display_width f32, display_height f32) bool {
	imgui.set_next_window_pos(imgui.get_main_viewport().WorkPos, imgui.Cond(imgui.Cond_.always), imgui.ImVec2_c{})
	imgui.set_next_window_size(imgui.ImVec2_c{ x: display_width, y: display_height }, imgui.Cond(imgui.Cond_.always))
	flags := imgui.WindowFlags(int(imgui.WindowFlags_.no_move) | int(imgui.WindowFlags_.no_resize))
	imgui.begin(c'Android Vulkan + FreeType', unsafe { nil }, flags)
	imgui.text_unformatted(c'Tap the button; rotate or background the app.', unsafe { nil })
	if imgui.button(c'Tap here', imgui.ImVec2_c{}) {
		unsafe { *tap_count = *tap_count + 1 }
	}
	imgui.same_line(0, -1)
	count_label := 'count = ${unsafe { *tap_count }}'
	imgui.text_unformatted(count_label.str, unsafe { nil })
	unsafe { count_label.free() }
	mut selection := TextSelection{}
	imgui.input_text(c'Text', text, usize(text_capacity), imgui.InputTextFlags(imgui.InputTextFlags_.callback_always),
		observe_text_selection, voidptr(&selection))
	imgui.text_unformatted(c'Committed:', unsafe { nil })
	imgui.same_line(0, -1)
	imgui.text_unformatted(text, unsafe { nil })
	if imgui.button(c'Copy text', imgui.ImVec2_c{}) {
		imgui.set_clipboard_text(text)
	}
	imgui.same_line(0, -1)
	if imgui.button(c'Read clipboard', imgui.ImVec2_c{}) && clipboard_capacity > 0 {
		clip := imgui.get_clipboard_text()
		unsafe {
			mut index := 0
			if clip != nil {
				for index < clipboard_capacity - 1 && clip[index] != 0 {
					clipboard_preview[index] = clip[index]
					index++
				}
			}
			clipboard_preview[index] = 0
		}
	}
	imgui.same_line(0, -1)
	if imgui.button(c'Clear preview', imgui.ImVec2_c{}) && clipboard_capacity > 0 {
		unsafe { clipboard_preview[0] = 0 }
	}
	imgui.text_unformatted(c'Clipboard preview:', unsafe { nil })
	imgui.same_line(0, -1)
	imgui.text_unformatted(clipboard_preview, unsafe { nil })
	selection_label := 'UTF-8 cursor ${selection.cursor}, selection ${selection.start}..${selection.end}'
	imgui.text_unformatted(selection_label.str, unsafe { nil })
	unsafe { selection_label.free() }
	changed := imgui.slider_float(c'UI zoom', zoom, 0.75, 2.0, c'%.3f', 0)
	size_label := 'Usable area ${int(display_width)} x ${int(display_height)}'
	imgui.text_unformatted(size_label.str, unsafe { nil })
	unsafe { size_label.free() }
	io := imgui.get_io_nil()
	controller := if (io.BackendFlags & int(imgui.BackendFlags_.has_gamepad)) != 0 {
		'Gamepad connected; use D-pad/stick and A to navigate'
	} else {
		'Gamepad waiting for controller input'
	}
	imgui.text_unformatted(controller.str, unsafe { nil })
	imgui.end()
	return changed
}
