// Source: src/TWM/GalleryInfo.cs
module gamescript

pub struct GalleryInfo {
pub mut:
	image_id              string   @[json: 'imageId'; required]
	additional_layers     []string @[json: 'additionalLayers']
	display_name          string   @[json: 'displayName'; required]
	display_order         int      @[json: 'displayOrder'; required]
	scale                 int = 2
	scrollbar_x           f32 @[json: 'scrollbarX']
	scrollbar_y           f32 @[json: 'scrollbarY']
	oversize              bool
	override_window_size  Vec2   @[json: 'overrideWindowSize']
	fit_horizontal        bool   @[json: 'fitHorizontal']
	fullscreen_blend_mode string @[json: 'fullscreenBlendMode']
}

pub fn (g GalleryInfo) has_custom_window_size() bool {
	return g.override_window_size.x > 0
}
