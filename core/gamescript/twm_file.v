// Source: src/TWM/Filesystem/TWMFile.cs
module gamescript

pub fn new_twm_file(icon string, name string, program LaunchableWindowType, arguments []string) TWMFileNode {
	return TWMFileNode{
		icon:     icon
		name:     name
		program:  program
		argument: arguments.clone()
	}
}
