// Stages the desktop demo with standard ImGui imports for builds and API checks.
module tooling

import os

// Keep the public demo's docking default and verify standard using the same
// source. Stage the demo to preserve its module root and bundled C headers.
pub fn stage_standard_demo(root string, source string, destination string) !string {
	mut source_relative := os.real_path(source).replace('\\', '/')
	root_absolute := os.real_path(root).replace('\\', '/')
	if source_relative == root_absolute {
		source_relative = ''
	} else if source_relative.starts_with(root_absolute + '/') {
		source_relative = source_relative[root_absolute.len + 1..]
	} else {
		return error('The demo source must be inside the demo directory: ${source}')
	}
	os.mkdir_all(destination)!
	for name in os.ls(root)! {
		if name !in ['.git', 'build'] {
			os.cp_all(os.join_path(root, name), os.join_path(destination, name), true)!
		}
	}
	for file in os.walk_ext(destination, '.v') {
		original := os.read_file(file)!
		mut lines := original.split('\n')
		for mut line in lines {
			trimmed := line.trim_space()
			if trimmed == 'import antono2.imgui' || trimmed.starts_with('import antono2.imgui //') {
				line = line.replace_once('import antono2.imgui', 'import antono2.imgui_std as imgui')
			} else if trimmed.starts_with('import antono2.imgui.') || trimmed.starts_with('import antono2.imgui as ') {
				line = line.replace_once('import antono2.imgui', 'import antono2.imgui_std')
			}
		}
		updated := lines.join('\n')
		if updated != original {
			os.write_file(file, updated)!
		}
	}
	return os.join_path(destination, source_relative)
}
