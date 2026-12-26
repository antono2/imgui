// Run keyboard and text-input render probes in an available iPhone Simulator.
module tooling

import os
import time

const ios_bundle_id = 'io.antono2.vimgui.ios-demo'
const metal_status_file = 'vimgui-metal-status.txt'
const simulator_command_timeout = 3 * time.minute
const simulator_boot_timeout = 6 * time.minute

struct SimulatorSmoke {
	argument string
	status   string
}

const simulator_smokes = [
	SimulatorSmoke{'--keyboard-smoke', 'keyboard_input_frame_completed'},
	SimulatorSmoke{'--composition-smoke', 'composition_frame_completed'},
	SimulatorSmoke{'--overflow-smoke', 'overflow_fallback_frame_completed'},
]

fn simulator_udid(listing string) ?string {
	for line in listing.split_into_lines() {
		if !line.trim_space().starts_with('iPhone ') {
			continue
		}
		// Device lines contain a UUID followed by a parenthesized boot state.
		for segment in line.split('(')[1..] {
			id := segment.all_before(')')
			if id.len == 36 && id.split('-').map(it.len) == [8, 4, 4, 4, 12]
				&& id.bytes().all(it.is_hex_digit() || it == `-`) {
				return id
			}
		}
	}
	return none
}

fn simulator_output(program string, args []string, deadline time.Duration) !string {
	label := '${program} ${args.join(' ')}'
	println('Running ${label}')
	mut child := os.new_process(executable(program)!)
	child.set_args(args)
	child.set_redirect_stdio()
	child.use_pgroup = true
	child.run()
	defer { child.close() }
	timer := time.new_stopwatch()
	mut stdout := ''
	mut stderr := ''
	for child.is_alive() {
		stdout += child.stdout_read()
		stderr += child.stderr_read()
		if timer.elapsed() >= deadline {
			child.signal_pgkill()
			child.wait()
			return error('${label} timed out after ${deadline}\n${stdout}${stderr}')
		}
		time.sleep(100 * time.millisecond)
	}
	for chunk := child.pipe_read(.stdout) or { '' }; chunk != ''; chunk = child.pipe_read(.stdout) or { '' } {
		stdout += chunk
	}
	for chunk := child.pipe_read(.stderr) or { '' }; chunk != ''; chunk = child.pipe_read(.stderr) or { '' } {
		stderr += chunk
	}
	if child.code != 0 {
		return error('${label} failed with exit code ${child.code}\n${stdout}${stderr}')
	}
	return (stdout + '\n' + stderr).trim_space()
}

fn run_simulator_probes(xcrun string, device string, status_path string) ! {
	mut failures := []string{}
	for smoke in simulator_smokes {
		if os.exists(status_path) {
			os.rm(status_path)!
		}
		// Each app exits after reporting its Metal result. The launch flag also
		// clears any previous instance left behind by a timed-out probe.
		log := simulator_output(xcrun, ['simctl', 'launch', '--console-pty',
			'--terminate-running-process', device, ios_bundle_id, smoke.argument],
			simulator_command_timeout) or {
			failures << '${smoke.argument}: ${err}'
			continue
		}
		if log != '' {
			println(log)
		}
		// simctl can lose the last console line as a quick probe exits.
		status := os.read_file(status_path) or {
			failures << '${smoke.argument}: no Metal frame result (expected ${smoke.status})'
			continue
		}
		println('iOS Simulator Metal status: ${status.trim_space()}')
		if status.trim_space() != smoke.status {
			failures << '${smoke.argument}: expected ${smoke.status}, received ${status.trim_space()}'
		}
	}
	if failures.len != 0 {
		return error(failures.join('\n'))
	}
	println('All three iOS Simulator Metal probes completed.')
}

pub fn ios_simulator_smoke(args []string) ! {
	usage := 'Usage: v run scripts/run_ios_simulator_smoke.vsh path/to/vimgui_ios_demo.app'
	if args in [['--help'], ['-h']] {
		println(usage)
		return
	}
	if args.len != 1 || !os.is_dir(args[0]) {
		return error_with_code(usage, 2)
	}
	app := os.abs_path(args[0])
	listing := simulator_output('xcrun', ['simctl', 'list', 'devices', 'available'],
		simulator_command_timeout)!
	device := simulator_udid(listing) or {
		return error('No available iPhone Simulator runtime.')
	}
	defer {
		_ = simulator_output('xcrun', ['simctl', 'shutdown', device], simulator_command_timeout) or {
			eprintln(err)
			''
		}
	}
	println(simulator_output('xcrun', ['simctl', 'bootstatus', device, '-b'], simulator_boot_timeout)!)
	simulator_output('codesign', ['--force', '--sign', '-',
		os.join_path(app, 'Frameworks', 'libvimgui_std.dylib')], simulator_command_timeout)!
	simulator_output('codesign', ['--force', '--sign', '-', app], simulator_command_timeout)!
	simulator_output('xcrun', ['simctl', 'install', device, app], simulator_command_timeout)!
	container := simulator_output('xcrun', ['simctl', 'get_app_container', device, ios_bundle_id,
		'data'], simulator_command_timeout)!
	run_simulator_probes('xcrun', device, os.join_path(container, 'tmp', metal_status_file))!
}
