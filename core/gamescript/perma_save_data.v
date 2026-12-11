// Source: src/PermaSaveData.cs
module gamescript

pub struct PermaSaveData {
pub mut:
	perma_flag_data []u64  @[json: 'permaFlagData']
	perma_var_data  []int  @[json: 'permaVarData']
	player_name     string @[json: 'playerName']
}
