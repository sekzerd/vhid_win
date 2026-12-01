@[has_globals]
module vhid_win

// Win32 constants, structures and DLL bindings used by the library.
//
// The DLL entry points are resolved at run time with the `dl` module
// (LoadLibraryW + GetProcAddress), the V equivalent of the syscall.NewLazyDLL
// bindings of the Go original. Nothing here needs cgo, a C compiler or a third
// party package: only the DLLs that ship with Windows are called.
import dl
import strconv

const digcf_present = u32(0x00000002)
const digcf_device_interface = u32(0x00000010)
const error_no_more_items = u32(259)
const generic_read = u32(0x80000000)
const generic_write = u32(0x40000000)
const file_share_read = u32(0x00000001)
const file_share_write = u32(0x00000002)
const open_existing = u32(3)

// IOCTL_HID_GET_DEVICE_DESCRIPTOR is
// CTL_CODE(FILE_DEVICE_KEYBOARD, 0x00, METHOD_BUFFERED, FILE_ANY_ACCESS).
const ioctl_hid_get_device_descriptor = u32(0x000B0000)

// HIDP_STATUS_SUCCESS is the NTSTATUS HidP_GetCaps returns on success.
const hidp_status_success = u32(0x00110000)
const format_message_from_system = u32(0x00001000)
const format_message_ignore_inserts = u32(0x00000200)

// input_buffer_count is the number of input reports the driver queues for
// an open collection (best effort, see HidDeviceEndpoint.open).
const input_buffer_count = u32(64)
const string_descriptor_u16_count = 128
const device_instance_id_u16_count = 256
const parent_device_id_u16_count = 256
const interface_detail_path_u16_count = 1024
const hid_descriptor_byte_count = 9

// Function types of the imported entry points. Windows calls them with the
// stdcall/Win64 ABI, which is what V emits for these declarations.
type FnCreateFileW = fn (file_name &u16, desired_access u32, share_mode u32, security_attributes voidptr, creation_disposition u32, flags_and_attributes u32, template_file voidptr) voidptr
type FnCloseHandle = fn (handle voidptr) bool
type FnWriteFile = fn (handle voidptr, buffer voidptr, bytes_to_write u32, bytes_written &u32, overlapped voidptr) bool
type FnReadFile = fn (handle voidptr, buffer voidptr, bytes_to_read u32, bytes_read &u32, overlapped voidptr) bool
type FnDeviceIoControl = fn (handle voidptr, control_code u32, in_buffer voidptr, in_size u32, out_buffer voidptr, out_size u32, bytes_returned &u32, overlapped voidptr) bool
type FnGetLastError = fn () u32
type FnFormatMessageW = fn (flags u32, source voidptr, message_id u32, language_id u32, buffer &u16, size u32, arguments voidptr) u32

type FnSetupDiGetClassDevsW = fn (class_guid &u8, enumerator &u16, hwnd_parent voidptr, flags u32) voidptr
type FnSetupDiEnumDeviceInterfaces = fn (set voidptr, info voidptr, interface_class_guid &u8, index u32, class_data &SpDeviceInterfaceData) bool
type FnSetupDiGetDeviceInterfaceDetailW = fn (set voidptr, class_data &SpDeviceInterfaceData, detail &SpDeviceInterfaceDetailData, detail_size u32, required &u32, info &SpDeviceInfoData) bool
type FnSetupDiGetDeviceInstanceIdW = fn (set voidptr, info &SpDeviceInfoData, buffer &u16, buffer_size u32, required &u32) bool
type FnSetupDiDestroyDeviceInfoList = fn (set voidptr) bool

type FnHidDGetAttributes = fn (handle voidptr, attributes &HidAttributes) bool
type FnHidDGetString = fn (handle voidptr, buffer &u16, buffer_size u32) bool
type FnHidDGetPreparsedData = fn (handle voidptr, preparsed_data &voidptr) bool
type FnHidDFreePreparsedData = fn (preparsed_data voidptr) bool
type FnHidPGetCaps = fn (preparsed_data voidptr, caps &HidpCaps) u32
type FnHidPGetValueCaps = fn (report_type u32, value_caps &HidpValueCaps, value_caps_length &u16, preparsed_data voidptr) u32
type FnHidPGetButtonCaps = fn (report_type u32, button_caps &HidpButtonCaps, button_caps_length &u16, preparsed_data voidptr) u32
type FnHidDGetFeature = fn (handle voidptr, buffer voidptr, buffer_size u32) bool
type FnHidDSetFeature = fn (handle voidptr, buffer voidptr, buffer_size u32) bool
type FnHidDSetNumInputBuffers = fn (handle voidptr, number u32) bool

type FnCmGetParent = fn (parent &u32, dev_inst u32, flags u32) u32
type FnCmGetDeviceIDW = fn (dev_inst u32, buffer &u16, buffer_len u32, buffer_len_actual u32) u32

// SpDeviceInterfaceData mirrors SP_DEVICE_INTERFACE_DATA (32 bytes on x64).
struct SpDeviceInterfaceData {
mut:
	cb_size u32
	// interface_class_guid is a GUID: Data1 u32, Data2 u16, Data3 u16, Data4 [8]u8.
	interface_class_guid [16]u8
	flags                u32
	reserved             usize
}

// SpDeviceInfoData mirrors SP_DEVINFO_DATA.
struct SpDeviceInfoData {
mut:
	cb_size    u32
	class_guid [16]u8
	dev_inst   u32
	reserved   usize
}

// SpDeviceInterfaceDetailData mirrors SP_DEVICE_INTERFACE_DETAIL_DATA_W: a
// cbSize DWORD followed by a WCHAR path of required length. V has no flexible
// arrays, so the path is a fixed tail that is generously sized; Windows grows
// nothing beyond the required length it reported.
struct SpDeviceInterfaceDetailData {
mut:
	cb_size u32
	path    [interface_detail_path_u16_count]u16
}

// HidAttributes mirrors HIDD_ATTRIBUTES (12 bytes).
struct HidAttributes {
mut:
	size           u32
	vendor_id      u16
	product_id     u16
	version_number u16
}

// HidpCaps mirrors HIDP_CAPS (66 bytes).
struct HidpCaps {
mut:
	usage                        u16
	usage_page                   u16
	input_report_byte_length     u16
	output_report_byte_length    u16
	feature_report_byte_length   u16
	reserved                     [17]u16
	number_link_collection_nodes u16
	number_input_button_caps     u16
	number_input_value_caps      u16
	number_input_data_indices    u16
	number_output_button_caps    u16
	number_output_value_caps     u16
	number_output_data_indices   u16
	number_feature_button_caps   u16
	number_feature_value_caps    u16
	number_feature_data_indices  u16
}

// HidpValueCaps / HidpButtonCaps are the HIDP_VALUE_CAPS and HIDP_BUTTON_CAPS
// headers the library binds but does not use yet; they are kept for API
// parity with the Go bindings.
struct HidpValueCaps {
mut:
	usage_page      u16
	report_id       u8
	is_range        bool
	bit_field       bool
	link_collection u16
	link_usage_page u16
	link_usage      u16
	usage_min       u16
	usage_max       u16
	string_min      u16
	string_max      u16
	designator_min  u16
	designator_max  u16
	data_index_min  u16
	data_index_max  u16
	units           u32
	units_exp       u32
	bit_field_flags u32
	bit_size        u32
	report_count    u32
	report_size     u32
	report_offset   u32
	reserved        u32
}

struct HidpButtonCaps {
mut:
	usage_page      u16
	report_id       u8
	is_range        bool
	bit_field       bool
	link_collection u16
	link_usage_page u16
	link_usage      u16
	usage_min       u16
	usage_max       u16
	string_min      u16
	string_max      u16
	designator_min  u16
	designator_max  u16
	data_index_min  u16
	data_index_max  u16
	reserved        u32
}

// DeviceInterface is one HID top-level collection interface.
struct DeviceInterface {
	path string
	// device_id identifies the physical device: the parent devnode ID, which
	// all collections of one device share. See parent_device_id.
	device_id string
}

// Api holds the resolved entry points of the DLLs.
struct Api {
mut:
	loaded bool

	// kernel32.dll
	create_file_w     FnCreateFileW     = unsafe { nil }
	close_handle      FnCloseHandle     = unsafe { nil }
	write_file        FnWriteFile       = unsafe { nil }
	read_file         FnReadFile        = unsafe { nil }
	device_io_control FnDeviceIoControl = unsafe { nil }
	get_last_error    FnGetLastError    = unsafe { nil }
	format_message_w  FnFormatMessageW  = unsafe { nil }

	// setupapi.dll
	setup_di_get_class_devs_w              FnSetupDiGetClassDevsW             = unsafe { nil }
	setup_di_enum_device_interfaces        FnSetupDiEnumDeviceInterfaces      = unsafe { nil }
	setup_di_get_device_interface_detail_w FnSetupDiGetDeviceInterfaceDetailW = unsafe { nil }
	setup_di_get_device_instance_id_w      FnSetupDiGetDeviceInstanceIdW      = unsafe { nil }
	setup_di_destroy_device_info_list      FnSetupDiDestroyDeviceInfoList     = unsafe { nil }

	// hid.dll
	hid_d_get_attributes           FnHidDGetAttributes      = unsafe { nil }
	hid_d_get_manufacturer_string  FnHidDGetString          = unsafe { nil }
	hid_d_get_product_string       FnHidDGetString          = unsafe { nil }
	hid_d_get_serial_number_string FnHidDGetString          = unsafe { nil }
	hid_d_get_preparsed_data       FnHidDGetPreparsedData   = unsafe { nil }
	hid_d_free_preparsed_data      FnHidDFreePreparsedData  = unsafe { nil }
	hid_p_get_caps                 FnHidPGetCaps            = unsafe { nil }
	hid_p_get_value_caps           FnHidPGetValueCaps       = unsafe { nil }
	hid_p_get_button_caps          FnHidPGetButtonCaps      = unsafe { nil }
	hid_d_get_feature              FnHidDGetFeature         = unsafe { nil }
	hid_d_set_feature              FnHidDSetFeature         = unsafe { nil }
	hid_d_set_num_input_buffers    FnHidDSetNumInputBuffers = unsafe { nil }

	// cfgmgr32.dll
	cm_get_parent      FnCmGetParent    = unsafe { nil }
	cm_get_device_id_w FnCmGetDeviceIDW = unsafe { nil }
}

__global g_api = Api{}

// ensure_api loads the DLLs once and returns the shared entry point table.
fn ensure_api() !&Api {
	if g_api.loaded {
		return &g_api
	}

	kernel32 := dl.open('kernel32.dll', dl.rtld_now)
	if usize(kernel32) == 0 {
		return error('vhid_win: LoadLibrary(kernel32.dll): ${dl.dlerror()}')
	}
	setupapi := dl.open('setupapi.dll', dl.rtld_now)
	if usize(setupapi) == 0 {
		return error('vhid_win: LoadLibrary(setupapi.dll): ${dl.dlerror()}')
	}
	hidapi := dl.open('hid.dll', dl.rtld_now)
	if usize(hidapi) == 0 {
		return error('vhid_win: LoadLibrary(hid.dll): ${dl.dlerror()}')
	}
	cfgmgr := dl.open('cfgmgr32.dll', dl.rtld_now)
	if usize(cfgmgr) == 0 {
		return error('vhid_win: LoadLibrary(cfgmgr32.dll): ${dl.dlerror()}')
	}

	g_api.create_file_w = unsafe { FnCreateFileW(proc(kernel32, 'CreateFileW')!) }
	g_api.close_handle = unsafe { FnCloseHandle(proc(kernel32, 'CloseHandle')!) }
	g_api.write_file = unsafe { FnWriteFile(proc(kernel32, 'WriteFile')!) }
	g_api.read_file = unsafe { FnReadFile(proc(kernel32, 'ReadFile')!) }
	g_api.device_io_control = unsafe { FnDeviceIoControl(proc(kernel32, 'DeviceIoControl')!) }
	g_api.get_last_error = unsafe { FnGetLastError(proc(kernel32, 'GetLastError')!) }
	g_api.format_message_w = unsafe { FnFormatMessageW(proc(kernel32, 'FormatMessageW')!) }

	g_api.setup_di_get_class_devs_w = unsafe { FnSetupDiGetClassDevsW(proc(setupapi, 'SetupDiGetClassDevsW')!) }
	g_api.setup_di_enum_device_interfaces = unsafe { FnSetupDiEnumDeviceInterfaces(proc(setupapi, 'SetupDiEnumDeviceInterfaces')!) }
	g_api.setup_di_get_device_interface_detail_w = unsafe { FnSetupDiGetDeviceInterfaceDetailW(proc(setupapi, 'SetupDiGetDeviceInterfaceDetailW')!) }
	g_api.setup_di_get_device_instance_id_w = unsafe { FnSetupDiGetDeviceInstanceIdW(proc(setupapi, 'SetupDiGetDeviceInstanceIdW')!) }
	g_api.setup_di_destroy_device_info_list = unsafe { FnSetupDiDestroyDeviceInfoList(proc(setupapi, 'SetupDiDestroyDeviceInfoList')!) }

	g_api.hid_d_get_attributes = unsafe { FnHidDGetAttributes(proc(hidapi, 'HidD_GetAttributes')!) }
	g_api.hid_d_get_manufacturer_string = unsafe { FnHidDGetString(proc(hidapi, 'HidD_GetManufacturerString')!) }
	g_api.hid_d_get_product_string = unsafe { FnHidDGetString(proc(hidapi, 'HidD_GetProductString')!) }
	g_api.hid_d_get_serial_number_string = unsafe { FnHidDGetString(proc(hidapi, 'HidD_GetSerialNumberString')!) }
	g_api.hid_d_get_preparsed_data = unsafe { FnHidDGetPreparsedData(proc(hidapi, 'HidD_GetPreparsedData')!) }
	g_api.hid_d_free_preparsed_data = unsafe { FnHidDFreePreparsedData(proc(hidapi, 'HidD_FreePreparsedData')!) }
	g_api.hid_p_get_caps = unsafe { FnHidPGetCaps(proc(hidapi, 'HidP_GetCaps')!) }
	g_api.hid_p_get_value_caps = unsafe { FnHidPGetValueCaps(proc(hidapi, 'HidP_GetValueCaps')!) }
	g_api.hid_p_get_button_caps = unsafe { FnHidPGetButtonCaps(proc(hidapi, 'HidP_GetButtonCaps')!) }
	g_api.hid_d_get_feature = unsafe { FnHidDGetFeature(proc(hidapi, 'HidD_GetFeature')!) }
	g_api.hid_d_set_feature = unsafe { FnHidDSetFeature(proc(hidapi, 'HidD_SetFeature')!) }
	g_api.hid_d_set_num_input_buffers = unsafe { FnHidDSetNumInputBuffers(proc(hidapi, 'HidD_SetNumInputBuffers')!) }

	g_api.cm_get_parent = unsafe { FnCmGetParent(proc(cfgmgr, 'CM_Get_Parent')!) }
	g_api.cm_get_device_id_w = unsafe { FnCmGetDeviceIDW(proc(cfgmgr, 'CM_Get_Device_IDW')!) }

	g_api.loaded = true
	return &g_api
}

// proc resolves one exported symbol and fails when it is missing.
fn proc(lib voidptr, name string) !voidptr {
	p := dl.sym(lib, name)
	if usize(p) == 0 {
		return error('vhid_win: GetProcAddress(${name}): ${dl.dlerror()}')
	}
	return p
}

// is_invalid_handle reports whether h is INVALID_HANDLE_VALUE ((HANDLE)-1).
fn is_invalid_handle(h voidptr) bool {
	return usize(h) == ~usize(0)
}

// last_error returns the calling thread's last Win32 error code.
fn last_error() u32 {
	a := ensure_api() or { return 0 }
	return a.get_last_error()
}

// win_error renders a Win32 error code the way Go's "%w" of a syscall errno
// does: the code plus the system message when one exists.
fn win_error(code u32) string {
	if code == 0 {
		return 'error 0'
	}
	a := ensure_api() or { return 'error ${code}' }
	mut buffer := [256]u16{}
	n := a.format_message_w(format_message_from_system | format_message_ignore_inserts,
		unsafe { nil }, code, 0, &buffer[0], u32(buffer.len), unsafe { nil })
	if n == 0 {
		return 'error ${code}'
	}
	mut text := unsafe { string_from_wide(&buffer[0]) }
	text = text.trim_space()
	if text.len == 0 {
		return 'error ${code}'
	}
	return 'error ${code} (${text})'
}

// hid_interface_guid returns GUID_DEVINTERFACE_HID in the byte order Windows
// reads a GUID from: 4D1E55B2-F16F-11CF-88CB-001111000030.
fn hid_interface_guid() [16]u8 {
	return [u8(0xb2), 0x55, 0x1e, 0x4d, 0x6f, 0xf1, 0xcf, 0x11, 0x88, 0xcb, 0x00, 0x11, 0x11, 0x00,
		0x00, 0x30]!
}

// enumerate_interfaces lists every present HID device interface.
fn enumerate_interfaces() ![]DeviceInterface {
	api := ensure_api()!
	mut guid := hid_interface_guid()

	set := api.setup_di_get_class_devs_w(&guid[0], unsafe { nil }, unsafe { nil },
		digcf_present | digcf_device_interface)
	if is_invalid_handle(set) {
		return error('vhid_win: SetupDiGetClassDevs: ${win_error(last_error())}')
	}
	defer {
		api.setup_di_destroy_device_info_list(set)
	}

	mut interfaces := []DeviceInterface{}
	for i := u32(0); ; i++ {
		mut class_data := SpDeviceInterfaceData{}
		class_data.cb_size = u32(sizeof(SpDeviceInterfaceData))

		if !api.setup_di_enum_device_interfaces(set, unsafe { nil }, &guid[0], i, &class_data) {
			code := last_error()
			if code == error_no_more_items {
				break
			}
			return error('vhid_win: SetupDiEnumDeviceInterfaces(${i}): ${win_error(code)}')
		}

		detail := interface_detail(api, set, &class_data)!

		// Collections of one physical device are separate devnodes with
		// distinct instance IDs, so group them by their shared parent devnode.
		mut device_id := parent_device_id(api, detail.info)
		if device_id == '' {
			device_id = device_instance_id(api, set, detail.info)
		}

		interfaces << DeviceInterface{
			path:      detail.path
			device_id: device_id
		}
	}
	return interfaces
}

// InterfaceDetail is what SetupDiGetDeviceInterfaceDetail returns: the device
// interface path plus the device information element it belongs to.
struct InterfaceDetail {
	path string
	info SpDeviceInfoData
}

// interface_detail returns the device path of an enumerated interface together
// with the device information element it belongs to, which is what groups the
// collections of one physical device.
fn interface_detail(api &Api, set voidptr, class_data &SpDeviceInterfaceData) !InterfaceDetail {
	mut info := SpDeviceInfoData{}
	info.cb_size = u32(sizeof(SpDeviceInfoData))

	mut required := u32(0)
	api.setup_di_get_device_interface_detail_w(set, class_data, unsafe { nil }, 0,
		&required, unsafe { nil })
	if required == 0 {
		return error('vhid_win: SetupDiGetDeviceInterfaceDetail reported no size')
	}

	// cbSize of SP_DEVICE_INTERFACE_DETAIL_DATA_W: the DWORD plus the flexible
	// WCHAR array. Windows expects 5 on 32-bit builds and 8 on 64-bit ones.
	mut detail := SpDeviceInterfaceDetailData{
		cb_size: if sizeof(voidptr) == 8 { u32(8) } else { u32(5) }
	}
	if !api.setup_di_get_device_interface_detail_w(set, class_data, &detail,
		u32(sizeof(SpDeviceInterfaceDetailData)), &required, &info) {
		return error('vhid_win: SetupDiGetDeviceInterfaceDetail: ${win_error(last_error())}')
	}

	// The path starts right after the leading DWORD cbSize.
	path := unsafe { string_from_wide(&detail.path[0]) }
	if path == '' {
		return error('vhid_win: device interface path is empty')
	}
	return InterfaceDetail{ path: path, info: info }
}

// device_instance_id returns the device instance ID shared by all collections
// of one device, e.g. HID\VID_1234&PID_4321&MI_00\8&2d84e3db&0&0000. It returns
// an empty string when SetupAPI cannot provide one.
fn device_instance_id(api &Api, set voidptr, info SpDeviceInfoData) string {
	mut buffer := [device_instance_id_u16_count]u16{}
	mut required := u32(0)
	if !api.setup_di_get_device_instance_id_w(set, &info, &buffer[0], u32(buffer.len),
		&required) {
		return ''
	}
	return unsafe { string_from_wide(&buffer[0]) }
}

// create_file opens a HID collection for reading and writing.
fn create_file(path string) !voidptr {
	api := ensure_api()!
	wide := path.to_wide()
	h := api.create_file_w(wide, generic_read | generic_write, file_share_read | file_share_write,
		unsafe { nil }, open_existing, 0, unsafe { nil })
	unsafe { free(wide) }
	if is_invalid_handle(h) {
		return error('vhid_win: CreateFile ${path}: ${win_error(last_error())}')
	}
	return h
}

// close_handle releases an open collection handle.
fn close_handle(h voidptr) ! {
	api := ensure_api()!
	if !api.close_handle(h) {
		return error('vhid_win: CloseHandle: ${win_error(last_error())}')
	}
}

// attributes queries vendor ID, product ID and version of an open collection.
fn attributes(h voidptr) !HidAttributes {
	api := ensure_api()!
	mut attr := HidAttributes{}
	attr.size = u32(sizeof(HidAttributes))
	if !api.hid_d_get_attributes(h, &attr) {
		return error('vhid_win: HidD_GetAttributes: ${win_error(last_error())}')
	}
	return attr
}

// caps queries the report sizes of an open collection.
fn caps(h voidptr) !HidpCaps {
	api := ensure_api()!
	mut preparsed := voidptr(0)
	if !api.hid_d_get_preparsed_data(h, &preparsed) || usize(preparsed) == 0 {
		return error('vhid_win: HidD_GetPreparsedData: ${win_error(last_error())}')
	}
	defer {
		api.hid_d_free_preparsed_data(preparsed)
	}

	mut c := HidpCaps{}
	status := api.hid_p_get_caps(preparsed, &c)
	// HidP_GetCaps reports NTSTATUS: HIDP_STATUS_SUCCESS, or zero on drivers
	// that return a plain BOOLEAN. The Go original only accepted zero.
	if status != hidp_status_success && status != 0 {
		return error('vhid_win: HidP_GetCaps: status 0x${status:08x}')
	}
	return c
}

// device_string reads a string descriptor from an open collection with one of
// the HidD_GetXxxString entry points. The value is empty when the device does
// not provide it.
fn device_string(h voidptr, which FnHidDGetString) string {
	mut buffer := [string_descriptor_u16_count]u16{}
	if !which(h, &buffer[0], u32(buffer.len * 2)) {
		return ''
	}
	return unsafe { string_from_wide(&buffer[0]) }
}

// hid_version returns bcdHID from the HID descriptor, or 0 when unavailable.
fn hid_version(h voidptr) u16 {
	api := ensure_api() or { return 0 }
	// HID_DESCRIPTOR is 9 packed bytes; keep it as a byte buffer so nothing
	// shifts the fields.
	mut buffer := [hid_descriptor_byte_count]u8{}
	mut returned := u32(0)
	if !api.device_io_control(h, ioctl_hid_get_device_descriptor, unsafe { nil }, 0,
		&buffer[0], u32(buffer.len), &returned, unsafe { nil }) {
		return 0
	}
	if returned < 4 {
		return 0
	}
	return u16(buffer[2]) | (u16(buffer[3]) << 8)
}

// parent_device_id returns the device ID of the parent devnode of an open HID
// collection. Each top-level collection is a devnode of its own, but they all
// hang off the same interface devnode, so this is what groups the collections
// of one physical device. It returns an empty string when unavailable.
fn parent_device_id(api &Api, info SpDeviceInfoData) string {
	if info.dev_inst == 0 {
		return ''
	}

	mut parent := u32(0)
	// CM_Get_Parent returns CR_SUCCESS (0) on success.
	if api.cm_get_parent(&parent, info.dev_inst, 0) != 0 {
		return ''
	}

	mut buffer := [parent_device_id_u16_count]u16{}
	if api.cm_get_device_id_w(parent, &buffer[0], u32(buffer.len), 0) != 0 {
		return ''
	}
	return unsafe { string_from_wide(&buffer[0]) }
}

// interface_number extracts the USB interface number from a device path such as
// \\?\hid#vid_1234&pid_4321&mi_00&col03#8&2d84e3db&0&0002#{...}. It returns -1
// for devices that are not exposed per USB interface.
fn interface_number(path string) int {
	p := path.to_lower()
	i := p.index('&mi_') or { return -1 }
	if path.len < i + 6 {
		return -1
	}
	hex := path[i + 4..i + 6]
	n := parse_hex_u8(hex) or { return -1 }
	return int(n)
}

// parse_hex_u8 parses two hexadecimal digits into a byte. It fails for anything
// else, which is what strconv.ParseUint(_, 16, 8) does in the Go original.
fn parse_hex_u8(hex string) !u8 {
	n := strconv.parse_uint(hex, 16, 8)!
	return u8(n)
}
