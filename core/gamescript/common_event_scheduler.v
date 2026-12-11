module gamescript

pub struct CommonEventPlan {
pub mut:
	autorun_id   int
	parallel_ids []int
}

// Original TileMapManager.UpdateCommonEvents: one main autorun while idle,
// and independent parallel runners while their flags remain set. The shipped
// common-event catalog is ordered by ID; use that order, not V map iteration.
pub fn plan_common_events(world GameWorld, main_idle bool) CommonEventPlan {
	mut plan := CommonEventPlan{}
	for id, event in world.common_events {
		if event.trigger !in [1, 2] || !world.flags.is_flag_set(event.switch_id, world.flag_context) {
			continue
		}
		if event.trigger == 1 {
			if main_idle && (plan.autorun_id == 0 || id < plan.autorun_id) {
				plan.autorun_id = id
			}
		} else {
			plan.parallel_ids << id
		}
	}
	plan.parallel_ids.sort()
	return plan
}

// Map transfers invalidate map-local runners only (C# LoadMap).
pub fn keep_global_parallel_runners(runners map[int]EventRunner) map[int]EventRunner {
	mut kept := map[int]EventRunner{}
	for key, runner in runners {
		if key >= 10000 { kept[key] = runner }
	}
	return kept
}
