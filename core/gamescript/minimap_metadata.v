// Source: src/MinimapMetadata.cs
module gamescript

pub const minimap_metadata_path = 'oneshot_minimap_info.json'

pub struct MinimapMetadata {
pub mut:
	zones map[string][]MinimapInfo
}
