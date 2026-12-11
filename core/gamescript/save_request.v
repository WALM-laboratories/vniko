// Source: src/SaveRequest.cs
module gamescript

pub struct SaveRequest {
pub:
	file_name string
	data      string
pub mut:
	backups_enabled bool = true
}

pub fn new_save_request(file_name string, data string, backups_enabled bool) SaveRequest {
	return SaveRequest{
		file_name:       file_name
		data:            data
		backups_enabled: backups_enabled
	}
}
