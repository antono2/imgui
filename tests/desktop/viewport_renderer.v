// Exercise a detached GLFW/Vulkan viewport through creation, drawing and resize.
module main

import antono2.glfw
import antono2.imgui
import examples.glfw_vulkan
import os

const frame_limit = 100
const resize_frame = 35
const initial_width = 280
const initial_height = 230
const resized_width = 330
const resized_height = 480
const fixture_rows = 40
const viewport_offset = 24

struct ViewportSmoke {
mut:
	frame            int
	initial_vertices int
	resized_vertices int
}

fn initialize(_ voidptr) {
	assert imgui.configure_platform_viewports(true)
	mut io := imgui.get_io_nil()
	io.ConfigViewportsNoAutoMerge = true
}

fn draw(mut app glfw_vulkan.App, data voidptr) {
	mut state := unsafe { &ViewportSmoke(data) }
	if state.frame == 0 {
		assert app.docking_available, 'The viewport fixture requires the docking build'
	}
	main_viewport := imgui.get_main_viewport()
	// Position the test window beyond the main viewport to create a native window.
	imgui.set_next_window_pos(imgui.ImVec2{
		x: main_viewport.Pos.x + main_viewport.Size.x + viewport_offset
		y: main_viewport.Pos.y + viewport_offset
	}, imgui.Cond(imgui.Cond_.always), imgui.ImVec2{})
	width, height := if state.frame < resize_frame {
		initial_width, initial_height
	} else {
		resized_width, resized_height
	}
	imgui.set_next_window_size(imgui.ImVec2{ x: f32(width), y: f32(height) },
		imgui.Cond(imgui.Cond_.always))
	if imgui.begin(c'Verified Vulkan viewport', unsafe { nil },
		imgui.WindowFlags(imgui.WindowFlags_.no_saved_settings)) {
		for row in 1 .. fixture_rows + 1 {
			label := 'Vulkan viewport validation row ${row}'
			imgui.text_unformatted(label.str, unsafe { nil })
		}
		viewport := imgui.get_window_viewport()
		// Native creation is observable after the preceding frame was rendered.
		if viewport.ID != main_viewport.ID && viewport.PlatformWindowCreated
			&& !isnil(viewport.PlatformHandle) {
			native := unsafe { &glfw.Window(viewport.PlatformHandle) }
			actual := glfw.window_size(native)
			vertices := imgui.get_window_draw_list().VtxBuffer.Size
			if actual.width == initial_width && actual.height == initial_height
				&& state.frame < resize_frame {
				state.initial_vertices = vertices
			} else if actual.width == resized_width && actual.height == resized_height {
				state.resized_vertices = vertices
			}
		}
	}
	imgui.end()
	state.frame++
}

fn main() {
	os.setenv('VIMGUI_SMOKE_FRAMES', frame_limit.str(), true)
	mut state := ViewportSmoke{}
	glfw_vulkan.run(glfw_vulkan.Options{
		title:      'V ImGui: Vulkan viewport validation'
		initialize: initialize
	}, draw, &state)
	assert state.frame == frame_limit
	assert state.initial_vertices > 0, 'Initial detached viewport was never rendered'
	assert state.resized_vertices > state.initial_vertices, 'Resized detached viewport did not grow its draw data'
	println('Detached viewport rendered ${state.initial_vertices} vertices before resize and ${state.resized_vertices} after resize.')
}
