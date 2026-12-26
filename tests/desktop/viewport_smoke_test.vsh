// Confirm a lost X11 drag press is retried and an early demo exit is reported.
import os
import rand

const display_specification = '-screen 0 1600x1000x24'
const simulated_failure = 'viewport fixture exited before creating a window'

fn xdotool_fixture(args []string) !int {
	marker := os.getenv('VIMGUI_VIEWPORT_DROP_MARKER')
	if 'mousedown' in args && !os.exists(marker) {
		os.write_file(marker, 'Dropped the first title-bar press.\n')!
		return 0
	}
	result := os.exec([os.getenv('VIMGUI_VIEWPORT_REAL_XDOTOOL'), ...args])
	print(result.output)
	return result.exit_code
}

fn smoke_on_private_display(player string) os.Result {
	smoke := os.join_path(os.dir(os.dir(@DIR)), 'scripts', 'smoke_vulkan_viewport.vsh')
	return os.exec(['timeout', '35s', 'xvfb-run', '-a', '-s', display_specification, @VEXE, 'run',
		smoke, player])
}

fn check_regression(player string) ! {
	fixture := os.join_path(os.temp_dir(), 'vimgui viewport fixture ' + rand.uuid_v4())
	os.mkdir(fixture, mode: 0o700)!
	defer { os.rmdir_all(fixture) or {} }
	real_xdotool := os.find_abs_path_of_executable('xdotool')!
	os.symlink(os.executable(), os.join_path(fixture, 'xdotool'))!
	exiting_player := os.join_path(fixture, 'exiting-player')
	os.symlink(os.executable(), exiting_player)!
	marker := os.join_path(fixture, 'dropped-press')
	os.setenv('VIMGUI_VIEWPORT_DROP_MARKER', marker, true)
	os.setenv('VIMGUI_VIEWPORT_REAL_XDOTOOL', real_xdotool, true)
	os.setenv('PATH', fixture + os.path_delimiter + os.getenv('PATH'), true)

	recovered := smoke_on_private_display(player)
	if recovered.exit_code != 0 || !os.is_file(marker)
		|| !recovered.output.contains('attempt 2/') {
		return error('Expected the lost drag press to recover: ${recovered.output}')
	}
	print(recovered.output)

	exited := smoke_on_private_display(exiting_player)
	if exited.exit_code != 1 || !exited.output.contains('Demo exited with code 7')
		|| !exited.output.contains(simulated_failure) {
		return error('Expected an early exit with its diagnostics: ${exited.output}')
	}
	println('The smoke test reported the early demo exit and its diagnostics.')
}

fn main() {
	match os.file_name(os.args[0]) {
		'xdotool' {
			exit(xdotool_fixture(os.args[1..]) or {
				eprintln(err)
				exit(1)
			})
		}
		'exiting-player' {
			eprintln(simulated_failure)
			exit(7)
		}
		else {}
	}
	if os.args.len != 2 {
		eprintln('Usage: v run tests/desktop/viewport_smoke_test.vsh /path/to/v_imgui_demo')
		exit(2)
	}
	check_regression(os.abs_path(os.args[1])) or {
		eprintln(err)
		exit(1)
	}
}
