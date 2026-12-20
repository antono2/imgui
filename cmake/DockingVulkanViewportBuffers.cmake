# Build the docking Vulkan backend with viewport buffers indexed by the acquired swapchain image.
function(vimgui_docking_vulkan_backend source output)
	set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${source}")
	file(READ "${source}" backend)
	set(original [=[
    if (wrb->FrameRenderBuffers.Size == 0)
    {
        wrb->Index = 0;
        wrb->Count = v->ImageCount;
        wrb->FrameRenderBuffers.resize(wrb->Count);
        memset((void*)wrb->FrameRenderBuffers.Data, 0, wrb->FrameRenderBuffers.size_in_bytes());
    }
    IM_ASSERT(wrb->Count == v->ImageCount);
    wrb->Index = (wrb->Index + 1) % wrb->Count;
]=])
	set(replacement [=[
    // RenderWindow waits for the fence associated with this viewport's acquired image.
    // Use that image's buffers so growth never frees a buffer used by a different image.
    const bool window_owned = viewport_renderer_data->WindowOwned;
    const uint32_t image_count = window_owned ? viewport_renderer_data->Window.ImageCount : v->ImageCount;
    if (window_owned && wrb->Count != image_count)
    {
        // Swapchain creation and recreation wait for the device before changing ImageCount.
        ImGui_ImplVulkan_DestroyWindowRenderBuffers(v->Device, wrb, v->Allocator);
    }
    if (wrb->FrameRenderBuffers.Size == 0)
    {
        wrb->Index = 0;
        wrb->Count = image_count;
        wrb->FrameRenderBuffers.resize(wrb->Count);
        memset((void*)wrb->FrameRenderBuffers.Data, 0, wrb->FrameRenderBuffers.size_in_bytes());
    }
    IM_ASSERT(wrb->Count == image_count);
    wrb->Index = window_owned ? viewport_renderer_data->Window.FrameIndex : (wrb->Index + 1) % wrb->Count;
]=])
	string(FIND "${backend}" "${original}" position)
	if(position EQUAL -1)
		message(FATAL_ERROR "Dear ImGui's Vulkan draw buffer code changed. Review cmake/DockingVulkanViewportBuffers.cmake.")
	endif()
	string(REPLACE "${original}" "${replacement}" backend "${backend}")
	# Keep the CMake 3.16 minimum. file(GENERATE) rewrites the copy only when it changes.
	file(GENERATE OUTPUT "${output}" CONTENT "${backend}")
endfunction()
