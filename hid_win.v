module vhid_win

// HID devices for Windows, without cgo.
//
// The library talks to the Windows HID stack directly (setupapi.dll, hid.dll and
// cfgmgr32.dll) - the same APIs hidapi uses internally - through the `dl` module,
// so it needs no C compiler, no cgo and no third party package.
//
// A physical device usually exposes several top-level collections (for example a
// keyboard reports keys, consumer controls and vendor data through separate
// collections). `enumerate()` groups those collections per device: every
// `HidDevice` carries the device level identity (including the string descriptors
// such as `serial_number`) and a list of `HidDeviceEndpoint`, one per collection,
// and only endpoints whose `output_length` is not zero accept writes.
//
// HID reports are addressed by a report ID that is the first byte of the report.
// Reports passed to `write_report`, `write_feature_report` and
// `read_feature_report` therefore must start with that ID; the library pads them
// to the endpoint's report length, as Windows rejects buffers of any other size.
//
// Typical use:
//
//	devices := vhid_win.enumerate()!
//	for device in devices {
//		if device.vendor_id != 0x1234 || device.product_id != 0x4321 {
//			continue
//		}
//		for endpoint in device.endpoints {
//			if endpoint.output_length == 0 {
//				continue // input-only collection, writes are rejected
//			}
//			endpoint.open() or { continue }
//			println(endpoint.write_report([u8(0x05), 0x02])!)
//			endpoint.close()
//		}
//	}
pub struct HidDevice {
pub:
	vendor_id  u16
	product_id u16

	// version_number is the HID descriptor version (bcdHID). Drivers that do
	// not expose the HID descriptor fall back to release_number.
	version_number u16

	// product, manufacturer and serial_number are the string descriptors of
	// the device. They are empty when the device does not expose them, and are
	// shared by all collections of the device.
	product       string
	manufacturer  string
	serial_number string

	// interface_number is the USB interface number (the mi_XX part of an
	// interface path), or -1 when the device is not exposed per interface.
	interface_number int

	// release_number is the device release number (bcdDevice) reported through
	// HIDD_ATTRIBUTES.
	release_number u16

	// endpoints holds one entry per top-level collection of the device, in
	// enumeration order. Only endpoints with output_length > 0 accept
	// write_report; input-only collections reject writes.
pub mut:
	endpoints []&HidDeviceEndpoint
}

// enumerate returns the present HID devices.
//
// Collections that cannot be opened are skipped: Windows hands exclusive
// keyboard and mouse collections to the system, so their report sizes are
// unknown and they would be useless as endpoints. The device strings (product,
// manufacturer, serial_number) are read from an accessible collection of the
// device.
pub fn enumerate() ![]HidDevice {
	api := ensure_api()!
	interfaces := enumerate_interfaces()!

	mut devices := []HidDevice{}
	mut index := map[string]int{}

	for iface in interfaces {
		h := create_file(iface.path) or {
			continue
		}

		attr_result := attributes(h)
		caps_result := caps(h)
		manufacturer := device_string(h, api.hid_d_get_manufacturer_string)
		product := device_string(h, api.hid_d_get_product_string)
		serial_number := device_string(h, api.hid_d_get_serial_number_string)
		hid_version_number := hid_version(h)
		close_handle(h) or { /* the handle is only used above */
		}

		attr := attr_result or {
			continue
		}
		c := caps_result or {
			continue
		}
		mut version := hid_version_number
		if version == 0 {
			version = attr.version_number
		}

		device_iface_number := interface_number(iface.path)
		endpoint := &HidDeviceEndpoint{
			path:           iface.path
			usage:          c.usage
			usage_page:     c.usage_page
			input_length:   c.input_report_byte_length
			output_length:  c.output_report_byte_length
			feature_length: c.feature_report_byte_length
		}

		// Collections of one device share a device ID.
		mut key := iface.device_id
		if key == '' {
			key = interface_group_key(attr, device_iface_number)
		}

		if key in index {
			i := index[key]
			devices[i].endpoints << endpoint
			continue
		}

		index[key] = devices.len
		devices << HidDevice{
			vendor_id:        attr.vendor_id
			product_id:       attr.product_id
			version_number:   version
			product:          product
			manufacturer:     manufacturer
			serial_number:    serial_number
			interface_number: device_iface_number
			release_number:   attr.version_number
			endpoints:        [endpoint]
		}
	}

	return devices
}

// interface_group_key groups collections when SetupAPI does not provide an
// instance ID: vendor, product and interface number identify one device.
fn interface_group_key(attr HidAttributes, iface_number int) string {
	return '${attr.vendor_id:04X}:${attr.product_id:04X}:${iface_number}'
}
