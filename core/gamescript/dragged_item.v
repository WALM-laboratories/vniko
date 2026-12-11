module gamescript

// Callbacks and icon resources remain owned by the UI coordinator.
pub struct DraggedItem {
pub:
	icon_key   string
	source_key string
}

pub fn (d DraggedItem) position(mouse Vec2) Vec2 {
	return mouse + Vec2{-42, -36}
}

pub fn (d DraggedItem) opacity() f32 {
	return 0.5
}

pub interface DropTarget {
mut:
	on_drag_dropped(item DraggedItem, pos Vec2)
}
