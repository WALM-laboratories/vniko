// Source: src/EngineSpecificCode/SoundSaveData.cs
module gamescript

pub struct SoundSaveData {
pub mut:
	bg_mname  string @[json: 'BGMname']
	bg_mvol   f32    @[json: 'BGMvol']
	bg_mpitch f32    @[json: 'BGMpitch']
	bg_sname  string @[json: 'BGSname']
	bg_svol   f32    @[json: 'BGSvol']
	bg_spitch f32    @[json: 'BGSpitch']
}
