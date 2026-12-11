// Source: src/VariableManager.cs
module gamescript

pub const george_var = 47
pub const map_event_var = 4
pub const clock_seconds_2nd_digit = 101
pub const clock_seconds_1st_digit = 102
pub const clock_minutes_2nd_digit = 103
pub const clock_minutes_1st_digit = 104
pub const clock_hours_2nd_digit = 105
pub const clock_hours_1st_digit = 106
pub const clock_days_3rd_digit = 107
pub const clock_days_2nd_digit = 108
pub const clock_days_1st_digit = 109

pub struct VariableManager {
pub mut:
	total_variables int = 125
mut:
	variables []int
}

pub fn new_variable_manager(perma_vars bool) VariableManager {
	n := if perma_vars { 25 } else { 125 }
	return VariableManager{
		total_variables: n
		variables:       []int{len: n}
	}
}

pub fn (m VariableManager) get_variable(index int) int {
	if index < 0 || index >= m.total_variables || index >= m.variables.len { return 0 }
	return m.variables[index]
}

pub fn (mut m VariableManager) set_variable(index int, value int) bool {
	if index < 0 || index >= m.total_variables || index >= m.variables.len { return false }
	m.variables[index] = value
	return true
}

pub fn (m VariableManager) get_raw_var_data() []int {
	return m.variables.clone()
}

pub fn (mut m VariableManager) set_raw_var_data(data []int) {
	m.variables = data.clone()
}
