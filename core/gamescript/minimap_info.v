// Source: src/MinimapInfo.cs
module gamescript

pub struct MinimapInfo {
pub mut:
	map_id     int    @[json: 'MapId']
	offset     Vec2   @[json: 'Offset']
	image      string @[json: 'Image']
	warp_point Vec2   @[json: 'WarpPoint']
}

pub fn (m MinimapInfo) has_warp() bool {
	return m.warp_point.x != 0 && m.warp_point.y != 0
}
