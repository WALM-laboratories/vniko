// Source: src/EngineSpecificCode/MusicPlayerTrack.cs
module gamescript

pub struct MusicPlayerTrack {
pub mut:
	display_name  string @[json: 'displayName']
	track_number  int    @[json: 'trackNumber']
	default_speed int    @[json: 'defaultSpeed']
	track_id      string @[json: 'trackId']
}
