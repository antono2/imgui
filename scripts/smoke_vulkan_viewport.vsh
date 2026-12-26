// Detach and resize a GLFW demo viewport on Xvfb with Vulkan validation enabled.
import os
import rand
import time
import tooling

const window_timeout = 8 * time.second
const detach_timeout = 3 * time.second
const release_timeout = time.second
const shutdown_timeout = 5 * time.second
const poll_interval = 100 * time.millisecond
const frame_settle = 400 * time.millisecond
const drag_attempts = 3
const main_title = '^V ImGui: GLFW'
const detached_title = '^Dear ImGui Demo$'

fn xdotool(args ...string) !string {
	result := os.exec(['xdotool', ...args])
	if result.exit_code != 0 {
		return error('xdotool ${args.join(' ')} failed: ${result.output}')
	}
	return result.output.trim_space()
}

fn visible_window(pid int, title string) !string {
	result := os.exec(['xdotool', 'search', '--all', '--onlyvisible', '--pid', pid.str(), '--name',
		title])
	output := result.output.trim_space()
	if result.exit_code == 1 && output == '' {
		return ''
	}
	windows := output.split_into_lines()
	if result.exit_code != 0 || windows.len == 0
		|| windows.any(it == '' || !it.bytes().all(it.is_digit())) {
		return error('Could not search for visible windows matching ${title}: ${output}')
	}
	return if windows.len == 1 { windows[0] } else { '' }
}

fn wait_for_window(mut app os.Process, mut output_chunks []string, title string, limit time.Duration) !string {
	timer := time.new_stopwatch()
	for {
		output_chunks << app.stdout_read()
		if !app.is_alive() {
			return error('Demo exited with code ${app.code} while waiting for ${title}')
		}
		window := visible_window(app.pid, title)!
		if window != '' || timer.elapsed() >= limit {
			return window
		}
		time.sleep(poll_interval)
	}
}

fn detach_viewport(mut app os.Process, mut output_chunks []string, main_window string) !string {
	for attempt in 1 .. drag_attempts + 1 {
		println('Detaching the demo viewport, attempt ${attempt}/${drag_attempts}.')
		drag_viewport(mut app, mut output_chunks, main_window)!
		// Resolve the viewport again after releasing the drag and before resizing it.
		after_release := wait_for_window(mut app, mut output_chunks, detached_title, release_timeout)!
		if after_release != '' {
			return after_release
		}
	}
	return error('No detached window matching ${detached_title} after ${drag_attempts} drags')
}

fn drag_viewport(mut app os.Process, mut output_chunks []string, main_window string) ! {
	// Press on the demo title bar before crossing the main window boundary.
	xdotool('mousemove', '--window', main_window, '830', '30', 'mousedown', '1')!
	defer { xdotool('mouseup', '1') or {} }
	xdotool('mousemove', '--window', main_window, '1000', '50')!
	time.sleep(frame_settle)
	xdotool('mousemove', '--window', main_window, '1360', '115')!
	// Keep the drag active until the renderer has created a separate X11 window.
	wait_for_window(mut app, mut output_chunks, detached_title, detach_timeout)!
}

fn interact(mut app os.Process, mut output_chunks []string) ! {
	println('Waiting for the main GLFW window.')
	main_window := wait_for_window(mut app, mut output_chunks, main_title, window_timeout)!
	if main_window == '' {
		return error('No visible main GLFW window within ${window_timeout.str()}')
	}
	xdotool('windowfocus', main_window)!
	time.sleep(frame_settle)
	// Toggle platform viewports once. A failed drag retries the gesture, not the toggle.
	xdotool('mousemove', '--window', main_window, '77', '136', 'click', '1')!
	time.sleep(frame_settle)
	detached := detach_viewport(mut app, mut output_chunks, main_window)!

	println('Resizing the detached viewport.')
	// Expand the detached demo's controls to force vertex and index buffer growth.
	xdotool('mousemove', '--window', detached, '17', '145', 'click', '1')!
	xdotool('windowsize', detached, '410', '540')!
	time.sleep(frame_settle)
	xdotool('windowsize', detached, '380', '560')!
	time.sleep(frame_settle)
	println('Closing the demo.')
	xdotool('windowfocus', main_window)!
	xdotool('keydown', 'Escape')!
	time.sleep(frame_settle)
	xdotool('keyup', 'Escape')!
	timer := time.new_stopwatch()
	for app.is_alive() {
		output_chunks << app.stdout_read()
		if timer.elapsed() >= shutdown_timeout {
			return error('Demo did not close within ${shutdown_timeout.str()} after Escape')
		}
		time.sleep(poll_interval)
	}
}

fn exercise_viewport(player string) ! {
	mut app := os.new_process(player)
	app.set_redirect_stdio_merged()
	app.run()
	defer {
		if app.is_alive() {
			app.signal_kill()
			app.status = .running
		}
		app.wait()
		app.close()
	}
	mut output_chunks := []string{}
	interact(mut app, mut output_chunks) or {
		output_chunks << app.stdout_read()
		return error('${err}\n${output_chunks.join('')}')
	}
	for chunk := app.pipe_read(.stdout) or { '' }; chunk != ''; chunk = app.pipe_read(.stdout) or { '' } {
		output_chunks << chunk
	}
	diagnostics := output_chunks.join('')
	output := diagnostics.to_lower()
	if app.code != 0 || output.contains('validation error') || output.contains('vuid-')
		|| output.contains('failed to load') {
		return error('Vulkan viewport smoke test failed (exit ${app.code}):\n${diagnostics}')
	}
	println('Detached and resized the Vulkan viewport, then closed the demo without validation errors.')
}

fn main() {
	if os.args.len != 2 {
		eprintln('Usage: xvfb-run -a -s "-screen 0 1600x1000x24" v run scripts/smoke_vulkan_viewport.vsh /path/to/v_imgui_demo')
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
}
