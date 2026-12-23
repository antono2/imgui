// Let viewport drawing code use the same function name with either ImGui variant.
module imgui

// get_background_draw_list_viewport_ptr returns the background draw list for a
// viewport using the same API as the standard bindings.
pub fn get_background_draw_list_viewport_ptr(viewport &Viewport) &ImDrawList {
	return get_background_draw_list(viewport)
}
