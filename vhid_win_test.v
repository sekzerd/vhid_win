module vhid_win

// report_buffer must keep the report ID and pad the rest with zeros, exactly
// the way the Go original's TestReportBuffer expects.
fn test_report_buffer() {
	buf := report_buffer([u8(0x05), 0x02], 64, 'output') or { panic(err) }
	assert buf.len == 64
	assert buf[0] == 0x05
	assert buf[1] == 0x02
	for i in 2 .. 64 {
		assert buf[i] == 0
	}

	exact := report_buffer([u8(0x07), 0x01, 0x02], 3, 'output') or { panic(err) }
	assert exact.len == 3
	assert exact[0] == 0x07
	assert exact[1] == 0x01
	assert exact[2] == 0x02

	// A report longer than the endpoint accepts is rejected.
	report_buffer([u8(1), 2, 3], 2, 'output') or {
		assert err.msg() == 'vhid_win: output report is 3 bytes, endpoint accepts 2'
		return
	}
	assert false

	// A report without a report ID byte is rejected.
	report_buffer([]u8{}, 4, 'output') or {
		assert err.msg() == 'vhid_win: output report is empty'
		return
	}
	assert false

	// An endpoint without an output report is reported first, before the empty
	// report check, exactly like the length == 0 branch of the Go original.
	report_buffer([u8(0x01)], 0, 'output') or {
		assert err.msg() == 'vhid_win: endpoint has no output report'
		return
	}
	assert false
}

// interface_number must pick the mi_XX digits out of a device interface path.
fn test_interface_number() {
	path := '\\\\?\\hid#vid_1234&pid_4321&mi_02&col03#8&2d84e3db&0&0002#{4d1e55b2-f16f-11cf-88cb-001111000030}'
	assert interface_number(path) == 2
	// Keyboards and mice are not exposed per USB interface.
	assert interface_number('\\\\?\\hid#vid_046d&pid_c52b&col01#8&2d84e3db&0&0000#{4d1e55b2-f16f-11cf-88cb-001111000030}') == -1
}
