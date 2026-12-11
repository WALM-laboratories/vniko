module gamescript

fn test_local_achievement_without_service() {
	mut local := UnlockManager{
		known_achievements: ['A', 'B']
	}
	mut sync := new_achievement_sync(false, [])
	assert local.unlock(.achievement, 'A')
	sync.reconcile(local)
	assert sync.next_request() == none
	assert local.is_unlocked(.achievement, 'A')
	mut desktop := DesktopSaveData{
		current_theme:     'purple'
		current_wallpaper: 'default'
	}
	local.populate_desktop(mut desktop)
	mut restored := UnlockManager{}
	restored.load_desktop(desktop)
	assert restored.is_unlocked(.achievement, 'A')
}

fn test_failure_retry_and_stale_completion() {
	mut local := UnlockManager{
		known_achievements: ['A', 'B']
	}
	mut sync := new_achievement_sync(true, [])
	assert local.unlock(.achievement, 'A')
	assert local.unlock(.achievement, 'B')
	sync.reconcile(local)
	first := sync.next_request() or { panic('missing A') }
	assert first.id == 'A'
	assert sync.next_request() == none
	assert sync.complete(first.token, .failed)
	second := sync.next_request() or { panic('missing B') }
	assert second.id == 'B'
	assert !sync.complete(first.token, .granted)
	assert sync.complete(second.token, .unsupported)
	assert sync.next_request() == none
	assert local.achievements == ['A', 'B']
	sync.retry_deferred()
	retry := sync.next_request() or { panic('missing retry') }
	assert retry.id == 'A'
	assert retry.token != first.token
	assert sync.complete(retry.token, .already_granted)
	assert sync.confirmed_ids() == ['A']
	assert sync.next_request() == none
	assert !sync.complete(retry.token, .granted)
}

fn test_restore_pending_after_restart() {
	local := UnlockManager{
		achievements: ['A', 'B']
	}
	mut sync := new_achievement_sync(true, ['A'])
	sync.reconcile(local)
	request := sync.next_request() or { panic('missing B') }
	assert request.id == 'B'
	assert sync.complete(request.token, .unavailable)
	assert sync.next_request() == none
	mut restarted := new_achievement_sync(true, sync.confirmed_ids())
	restarted.reconcile(local)
	next := restarted.next_request() or { panic('missing B after restart') }
	assert next.id == 'B'
	assert restarted.complete(next.token, .granted)
	assert restarted.confirmed_ids() == ['A', 'B']
	assert restarted.next_request() == none
}
