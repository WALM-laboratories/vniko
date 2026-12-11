module main

import core.gamescript

struct MapMoodbubble {
 parent_id int
mut:
 state gamescript.Moodbubble
}

fn (mut s GameSession) spawn_moodbubble(id int, kind int, mut assets GameAssets) ! {
 parent := s.world.get_entity(id, id) or { return }
 if kind < 1 || kind > 5 { return error('invalid moodbubble type ${kind}') }
 mut height := 0
 if parent.graphic.character_name != '' {
  mut sheet := parent.graphic.character_name.to_lower()
  if sheet.starts_with('niko') && s.world.flags.is_flag_set(160, s.world.flag_context) { sheet = 'en' + sheet[4..] }
  tex := assets.load('npc/${sheet}')!
  height = tex.h / 4
 } else if parent.graphic.tile_id > 384 { height = 16 }
 s.bubbles << MapMoodbubble{parent_id: id, state: gamescript.new_moodbubble(unsafe { gamescript.BubbleType(kind) }, parent.state.pos, height)}
}

fn (mut s GameSession) tick_moodbubbles() {
 mut live := []MapMoodbubble{cap: s.bubbles.len}
 for mut bubble in s.bubbles {
  // C# retains the last parent position if the map entity was erased.
  pos := if parent := s.world.get_entity(bubble.parent_id, bubble.parent_id) { parent.state.pos } else { bubble.state.pos - gamescript.Vec2{0, bubble.state.offset_y * 256} }
  bubble.state.tick(pos)
  if !bubble.state.dead { live << bubble }
 }
 s.bubbles = live
}
