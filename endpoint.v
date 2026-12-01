module vhid_win

// HidDeviceEndpoint is a single top-level collection of a HidDevice.
pub struct HidDeviceEndpoint {
pub:
	// path is the device interface path used to open the collection.
	path           string
	usage          u16
	usage_page     u16
	input_length   u16
	output_length  u16
	feature_length u16

mut:
	// handle is the Win32 handle of the open collection, zero while closed.
	handle voidptr
}

// err_not_open_message is the message of the error the report methods return
// when the endpoint has not been opened, or after it was closed. Compare
// err.msg() against vhid_win.err_not_open_message.
pub const err_not_open_message = 'vhid_win: endpoint is not open'

fn err_not_open() IError {
	return error(err_not_open_message)
}

// open opens the endpoint with CreateFileW. Opening an already open endpoint is
// a no-op.
pub fn (mut e HidDeviceEndpoint) open() ! {
	if usize(e.handle) != 0 {
		return
	}
	h := create_file(e.path)!
	api := ensure_api()!
	// Best effort: a larger input queue makes read_report less likely to lose
	// reports between two reads.
	api.hid_d_set_num_input_buffers(h, input_buffer_count)
	e.handle = h
}

// close releases the endpoint handle with CloseHandle. Closing a closed endpoint
// is a no-op.
pub fn (mut e HidDeviceEndpoint) close() ! {
	if usize(e.handle) == 0 {
		return
	}
	handle := e.handle
	e.handle = voidptr(0)
	close_handle(handle)!
}

// write_report writes one output report. report must start with the report ID
// and is zero padded to output_length, because Windows only accepts buffers of
// exactly that size. It returns the number of bytes Windows reported as written.
pub fn (e &HidDeviceEndpoint) write_report(report []u8) !int {
	if usize(e.handle) == 0 {
		return err_not_open()
	}
	buf := report_buffer(report, int(e.output_length), 'output')!

	mut written := u32(0)
	api := ensure_api()!
	if !api.write_file(e.handle, buf.data, u32(buf.len), &written, unsafe { nil }) {
		return error('vhid_win: WriteFile: ${win_error(last_error())}')
	}
	return int(written)
}

// read_report reads one input report, blocking until the device sends one. The
// returned slice is input_length bytes long and starts with the report ID.
pub fn (e &HidDeviceEndpoint) read_report() ![]u8 {
	if usize(e.handle) == 0 {
		return err_not_open()
	}
	if e.input_length == 0 {
		return error('vhid_win: endpoint has no input report')
	}

	mut buf := []u8{len: int(e.input_length)}
	mut read := u32(0)
	api := ensure_api()!
	if !api.read_file(e.handle, buf.data, u32(buf.len), &read, unsafe { nil }) {
		return error('vhid_win: ReadFile: ${win_error(last_error())}')
	}
	if int(read) > buf.len {
		read = u32(buf.len)
	}
	return buf[..int(read)]
}

// write_feature_report writes one feature report with HidD_SetFeature. report
// must start with the report ID and is zero padded to feature_length.
pub fn (e &HidDeviceEndpoint) write_feature_report(report []u8) !int {
	if usize(e.handle) == 0 {
		return err_not_open()
	}
	buf := report_buffer(report, int(e.feature_length), 'feature')!

	api := ensure_api()!
	if !api.hid_d_set_feature(e.handle, buf.data, u32(buf.len)) {
		return error('vhid_win: HidD_SetFeature: ${win_error(last_error())}')
	}
	return buf.len
}

// read_feature_report reads the feature report identified by report_id with
// HidD_GetFeature. The returned slice is feature_length bytes long and starts
// with the report ID. Pass 0 for devices that do not use report IDs.
pub fn (e &HidDeviceEndpoint) read_feature_report(report_id u8) ![]u8 {
	if usize(e.handle) == 0 {
		return err_not_open()
	}
	if e.feature_length == 0 {
		return error('vhid_win: endpoint has no feature report')
	}

	mut buf := []u8{len: int(e.feature_length)}
	buf[0] = report_id
	api := ensure_api()!
	if !api.hid_d_get_feature(e.handle, buf.data, u32(buf.len)) {
		return error('vhid_win: HidD_GetFeature: ${win_error(last_error())}')
	}
	return buf
}

// report_buffer pads report with zeros to length, the buffer size Windows
// requires for the given report type.
fn report_buffer(report []u8, length int, kind string) ![]u8 {
	if length == 0 {
		return error('vhid_win: endpoint has no ${kind} report')
	}
	if report.len == 0 {
		return error('vhid_win: ${kind} report is empty')
	}
	if report.len > length {
		return error('vhid_win: ${kind} report is ${report.len} bytes, endpoint accepts ${length}')
	}

	mut buf := []u8{len: length}
	// Go's copy(buf, report) semantics: the report keeps the head of the buffer.
	for i in 0 .. report.len {
		buf[i] = report[i]
	}
	return buf
}
