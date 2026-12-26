// Build and run the detached viewport fixture on Lavapipe with Vulkan validation.
import os
import rand
import tooling

fn verify_viewport(demo string) ! {
	if !os.is_file(os.join_path(demo, 'v.mod')) {
		return error('Expected the checked-out demo source directory: ${demo}')
	}
	root := os.dir(@DIR)
	runtime := os.join_path(root, 'build', 'desktop-demo')
	module_path := tooling.demo_module_path(root, runtime)!
	scratch := os.join_path(os.temp_dir(), 'vimgui-viewport-' + rand.uuid_v4())
	os.mkdir(scratch, mode: 0o700)!
	defer { os.rmdir_all(scratch) or {} }
	player := os.join_path(scratch, 'viewport-renderer')
	source := os.join_path(root, 'tests', 'desktop', 'viewport_renderer.v')
	println('Building the native Vulkan viewport fixture.')
	// Match the compiler and native linkage used by the packaged Linux demo.
	tooling.command(tooling.compiler(), ['-cc', 'gcc', '-path', '${demo}|${module_path}', '-o',
		player, source])!

	tooling.use_lavapipe()!
	os.setenv('VK_INSTANCE_LAYERS', 'VK_LAYER_KHRONOS_validation', true)
	// Keep any ImGui settings inside the fixture directory.
	os.chdir(scratch)!
	println('Rendering and resizing a detached GLFW/Vulkan viewport.')
	result := os.exec([player])
	print(result.output)
	output := result.output.to_lower()
	if result.exit_code != 0 || output.contains('validation error') || output.contains('vuid-')
		|| output.contains('failed to load') {
		return error('Vulkan viewport validation failed (exit ${result.exit_code})')
	}
}

fn main() {
	if os.args.len != 2 {
		eprintln('Usage: xvfb-run -a -s "-screen 0 1600x1000x24" v run scripts/smoke_vulkan_viewport.vsh /path/to/demo-source')
		exit(2)
	}
	verify_viewport(os.abs_path(os.args[1])) or {
		eprintln(err)
		exit(1)
	}
}
