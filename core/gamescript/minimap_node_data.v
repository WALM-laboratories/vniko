// Source: src/MinimapNodeData.cs
module gamescript

pub const minimap_node_data_path = 'oneshot_minimap_nodes.json'

pub struct MinimapNodeData {
pub mut:
	zones map[string]map[string][]MinimapEdge
}
