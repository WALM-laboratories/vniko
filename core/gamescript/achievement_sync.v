module gamescript

// Optional export of locally unlocked achievements. No service or platform
// code is invoked here. Use one instance per platform/account session.
pub enum AchievementDelivery {
	granted
	already_granted
	unavailable
	failed
	unsupported
}

pub struct AchievementRequest {
pub:
	id    string
	token u64
}

pub struct AchievementSync {
mut:
	enabled     bool
	owned       []string
	confirmed   []string
	deferred    []string
	unsupported []string
	active      ?AchievementRequest
	sequence    u64
}

// Restore only confirmed IDs belonging to the current platform/account.
// A new instance must be used for a new session; host drops old callbacks.
pub fn new_achievement_sync(enabled bool, confirmed []string) AchievementSync {
	return AchievementSync{
		enabled:   enabled
		confirmed: confirmed.clone()
	}
}

// Reconcile from the local source of truth after loading or unlocking.
// No external result is ever applied to UnlockManager.
pub fn (mut s AchievementSync) reconcile(local UnlockManager) {
	s.owned = local.achievements.clone()
}

// The host pulls at most one request at a time, off the gameplay path.
pub fn (mut s AchievementSync) next_request() ?AchievementRequest {
	if !s.enabled { return none }
	if _ := s.active { return none }
	for id in s.owned {
		if id == '' || id in s.confirmed || id in s.deferred || id in s.unsupported { continue
		 }
		s.sequence++
		request := AchievementRequest{
			id:    id
			token: s.sequence
		}
		s.active = request
		return request
	}
	return none
}

// No errors propagate into gameplay. A late or mismatched completion is ignored.
// Host maps exceptions, service failures and timeouts to .failed/.unavailable.
pub fn (mut s AchievementSync) complete(token u64, result AchievementDelivery) bool {
	request := s.active or { return false }
	if request.token != token { return false }
	s.active = none
	match result {
		.granted, .already_granted {
			if request.id !in s.confirmed { s.confirmed << request.id }
		}
		.failed, .unavailable {
			s.deferred << request.id
		}
		.unsupported {
			s.unsupported << request.id
		}
	}

	return true
}

// Call only on a host-controlled retry schedule or when service recovers.
// No retry every frame. The host owns wall-clock time and timeouts.
pub fn (mut s AchievementSync) retry_deferred() {
	s.deferred.clear()
}

// Persist separately from desktop.dat, scoped to platform/account.
pub fn (s AchievementSync) confirmed_ids() []string {
	return s.confirmed.clone()
}
