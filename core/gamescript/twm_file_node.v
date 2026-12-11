// Source: src/TWM/Filesystem/TWMFileNode.cs
module gamescript

// Value representation of both virtual files and folder entries.
pub struct TWMFileNode {
pub mut:
	parent_path       string @[json: 'parentPath']
	name              string
	icon              string
	delete_restricted bool @[json: 'deleteRestricted']
	move_restricted   bool @[json: 'moveRestricted']
	is_folder         bool @[skip]
	program           LaunchableWindowType
	argument          []string
}
