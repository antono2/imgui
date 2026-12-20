// Detach and resize a GLFW demo viewport on Xvfb with Vulkan validation enabled.
import os
import rand
import time
import tooling

fn xdotool(args ...string) !string {
	mut command := ['xdotool']
	command << args
	result := os.exec(command)
	if result.exit_code != 0 {
		return error('xdotool ${args.join(' ')} failed: ${result.output}')
	}
	return result.output.trim_space()
}

fn find_window(title string) !string {
	// The platform window is created on a later frame after dragging.
	return xdotool('search', '--sync', '--onlyvisible', '--name', title)
}

fn exercise_viewport(player string) ! {
	mut app := os.new_process(player)
	app.set_redirect_stdio_merged()
	app.run()
	defer {
		if app.is_alive() { app.signal_kill() }
		app.wait()
		app.close()
	}
	main_window := find_window('^V ImGui: GLFW')!
	xdotool('windowfocus', main_window)!
	time.sleep(500 * time.millisecond)
	// The pinned demo has default window positions on a fresh display.
	xdotool('mousemove', '--window', main_window, '77', '136', 'click', '1')!
	time.sleep(500 * time.millisecond)
	xdotool('mousemove', '--window', main_window, '830', '30', 'mousedown', '1')!
	xdotool('mousemove', '--window', main_window, '1000', '50')!
	time.sleep(400 * time.millisecond)
	xdotool('mousemove', '--window', main_window, '1360', '115')!
	time.sleep(400 * time.millisecond)
	xdotool('mouseup', '1')!
	detached := find_window('^Dear ImGui Demo$')!
	// Expand the detached demo's controls to force vertex and index buffer growth.
	xdotool('mousemove', '--window', detached, '17', '145', 'click', '1')!
	xdotool('windowsize', detached, '410', '540')!
	time.sleep(400 * time.millisecond)
	xdotool('windowsize', detached, '380', '560')!
	time.sleep(400 * time.millisecond)
	xdotool('windowfocus', main_window)!
	xdotool('keydown', 'Escape')!
	time.sleep(250 * time.millisecond)
	xdotool('keyup', 'Escape')!
	diagnostics := app.stdout_slurp()
	app.wait()
	output := diagnostics.to_lower()
	if app.code != 0 || output.contains('validation error') || output.contains('vuid-')
		|| output.contains('failed to load') {
		return error('Vulkan viewport smoke test failed (exit ${app.code}):\n${diagnostics}')
	}
	println('Detached and resized the Vulkan viewport, then closed the demo without validation errors.')
}

if os.args.len != 2 {
	eprintln('Usage: timeout 60s xvfb-run -a -s "-screen 0 1600x1000x24" v run scripts/smoke_vulkan_viewport.vsh /path/to/v_imgui_demo')
	exit(2)
}
player := os.abs_path(os.args[1])
tooling.use_lavapipe() or { panic(err) }
directory := os.join_path(os.temp_dir(), 'vimgui-viewport-' + rand.uuid_v4())
os.mkdir(directory, mode: 0o700) or { panic(err) }
os.chdir(directory) or { panic(err) }
os.setenv('VK_INSTANCE_LAYERS', 'VK_LAYER_KHRONOS_validation', true)
os.unsetenv('VIMGUI_SMOKE_FRAMES')
exercise_viewport(player) or {
	eprintln(err)
	os.rmdir_all(directory) or {}
	exit(1)
}
os.rmdir_all(directory) or {}
