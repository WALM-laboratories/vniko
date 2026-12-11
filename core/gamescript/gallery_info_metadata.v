// Source: src/TWM/GalleryInfoMetadata.cs
module gamescript

pub const gallery_info_metadata_path = 'twm/cg_unlocks.json'

pub struct GalleryInfoMetadata {
pub mut:
	cg_list []GalleryInfo @[json: 'cgList']
}
