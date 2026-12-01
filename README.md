# vhid_win

A V USB HID library for Windows. Port of [`sekzerd/gohid_win`](https://github.com/sekzerd/gohid_win).

## How it works?

Simple, clean and easy to use. This library only calls system DLLs, through V's `dl` module
(`LoadLibraryW` + `GetProcAddress`), the same entry points the `syscall` package uses on the Go side:

```v
import dl

setupapi := dl.open('setupapi.dll') or { ... }
hidapi := dl.open('hid.dll') or { ... }
cfgmgr32 := dl.open('cfgmgr32.dll') or { ... }
```

- No need to install any driver
- No need for any other library
- No need to compile any C source code (no cgo, no C toolchain)

## How to use?

1. Get all HID devices

```v
// 1.1 get all HID devices
devices := vhid_win.enumerate() or {
	// handle error
	return
}

// 1.2 filter by vendor ID and product ID
mut matched := []vhid_win.HidDevice{}
for d in devices {
	if d.vendor_id == 0x1234 && d.product_id == 0x4321 {
		matched << d
	}
}
```

2. Get an endpoint of a matched device and write a report to its output endpoint

```v
for mut d in matched {
	// 2.1 endpoints are already filled by enumerate();
	//     one entry per top-level collection of the device
	for mut ep in d.endpoints {
		// 2.2 get an output endpoint (writes only work there)
		if ep.output_length == 0 {
			println('${ep.path}: no output report')
			continue
		}

		// 2.3 open the endpoint
		ep.open() or {
			println('${ep.path}: ${err.msg()}')
			continue
		}

		// 2.4 write a report
		// The first byte must be the report ID; the library pads the rest
		// with zeros up to ep.output_length, which Windows requires.
		payload := [u8(0x00), 0x05, 0x02]

		// We can write the payload to the output endpoint now.
		written := ep.write_report(payload) or {
			println('${ep.path}: ${err.msg()}')
			0
		}

		// 2.5 read a report when the collection also has an input report
		if ep.input_length != 0 {
			read := ep.read_report() or {
				println('${ep.path}: ${err.msg()}')
				[]u8{}
			}
			println(read)
		}

		// 2.6 close the endpoint
		ep.close() or {}
	}
}
```

Feature reports work the same way through `write_feature_report(bytes)` and
`read_feature_report(report_id)`; both pads and validate against
`ep.feature_length`.

## Semantics carried over from the Go library

- `enumerate()` skips collections that cannot be opened (keyboards and mice are
  usually held exclusively by the system).
- `HidDevice.endpoints` holds one endpoint per top-level collection, grouped by
  the physical device (`CM_Get_Parent` + `CM_Get_Device_IDW`), so collections of
  one device share a `HidDevice` entry with its product/manufacturer/serial
  strings.
- The first byte of every report is the report ID. `write_report`,
  `write_feature_report` and `read_feature_report` zero-pad or reject the
  buffer so its length matches the endpoint exactly, because Windows only
  accepts exact-length buffers.
- An endpoint with `output_length == 0` rejects writes with
  `vhid_win: endpoint has no output report`.
- All errors are `IError` values whose messages start with `vhid_win:`.

## Example

`examples/write_report` lists HID devices and sends one report to a matching one:

```
v run examples/write_report -h

# only list the devices, do not send anything
v run examples/write_report -vid 0x1234 -pid 0x4321 -list

# send the report ID 0x05 followed by 0x01 0x02
v run examples/write_report -vid 0x1234 -pid 0x4321 -data "05 01 02"
```

The flags are declared on a struct and parsed with `flag.to_struct`, so they also
accept `-vid=0x1234` and `--vid=0x1234`, and `-h` prints the generated help:

| flag    | short | default      | meaning                                   |
| ------- | ----- | ------------ | ----------------------------------------- |
| `-vid`  | `-v`  | `0x1234`     | vendor ID: hex `0x1234`                   |
| `-pid`  | `-p`  | `0x4321`     | product ID, same syntax                   |
| `-data` | `-d`  | `"05 01 02"` | hex bytes; the first one is the report ID |
| `-list` | `-l`  | `false`      | only list the matching devices            |
| `-help` | `-h`  | `false`      | print the help and exit                   |

`flag.to_struct` parses the IDs with Go's `strconv` rules, so `0x…` means hex and a
bare number means decimal; `-data` accepts `05 01`, `05,01`, `0x05 0x01` and `0501`.

## Full example
```
// write_report lists HID devices and sends one report to a matching one.
module main

import flag
import os
import time
import vhid_win

// Config mirrors the Go example's flags: -vid, -pid, -data and -list.
@[xdoc: 'List HID devices and send one report to a matching one.']
struct Config {
	vid       int    = 0x1234     @[short: v; xdoc: 'vendor id (16 bit, e.g. 0x1234)']
	pid       int    = 0x4321     @[short: p; xdoc: 'product id (16 bit, e.g. 0x4321)']
	data      string = '05 02 01' @[short: d; xdoc: 'hex bytes of the report, starting with the report ID']
	list      bool                @[short: l; xdoc: 'only list matching devices']
	show_help bool                @[long: help; short: h; xdoc: 'show this help and exit']
}

fn main() {
	// to_struct accepts the Go flag style the original example uses:
	// -vid 0x1234, -vid=0x1234, --vid=0x1234 and the -v/-p/-d/-l shorts.
	config, _ := flag.to_struct[Config](os.args, skip: 1) or { fatal(err.msg()) }
	if config.show_help {
		doc := flag.to_doc[Config](flag.DocConfig{
			name:        'write_report'
			description: 'List HID devices and send one report to a matching one.'
		}) or { fatal(err.msg()) }
		println(doc)
		return
	}

	if config.vid > 0xFFFF || config.pid > 0xFFFF {
		fatal('-vid and -pid must fit in 16 bits')
	}
	vid := config.vid
	pid := config.pid

	payload := parse_hex_bytes(config.data) or { fatal('invalid -data: ${err.msg()}') }
	if payload.len == 0 {
		fatal('invalid -data: no bytes')
	}

	devices := vhid_win.enumerate() or { fatal(err.msg()) }

	mut matched := []vhid_win.HidDevice{}
	for d in devices {
		if int(d.vendor_id) == vid && int(d.product_id) == pid {
			matched << d
		}
	}
	if matched.len == 0 {
		fatal('no HID device ${vid:04X}:${pid:04X} found (${devices.len} HID devices scanned)')
	}

	for d in matched {
		println('${d.vendor_id:04X}:${d.product_id:04X} version 0x${d.version_number:02x} release 0x${d.release_number:02x} interface ${d.interface_number}')
		println('  product      : "${d.product}"')
		println('  manufacturer : "${d.manufacturer}"')
		println('  serial       : "${d.serial_number}"')
		for ep in d.endpoints {
			println('  endpoint     : ${ep.path}')
			println('                 usage page 0x${ep.usage_page:04x} usage 0x${ep.usage:04x}, in/out/feature = ${ep.input_length}/${ep.output_length}/${ep.feature_length}')
		}
	}
	if config.list {
		return
	}

	// Input-only collections reject writes, so try every endpoint that declares
	// an output report until one accepts it.
	mut skipped := []string{}
	for mut d in matched {
		for mut ep in d.endpoints {
			if ep.output_length == 0 {
				skipped << '${ep.path}: no output report'
				continue
			}
			ep.open() or {
				skipped << '${ep.path}: ${err.msg()}'
				continue
			}
			written := ep.write_report(payload) or {
				skipped << '${ep.path}: ${err.msg()}'
				ep.close() or {}
				continue
			}

			println('data         : ${hex_bytes(payload)}')
			println('report       : ${ep.output_length} bytes, written ${written}, report ID 0x${payload[0]:02x}')
			time.sleep(1 * time.millisecond)

			read_data := ep.read_report() or {
				skipped << '${ep.path}: ${err.msg()}'
				ep.close() or {}
				continue
			}
			println('read data    : ${hex_bytes(read_data)}')
			time.sleep(1 * time.millisecond)
			ep.close() or {}
			return
		}
	}

	for s in skipped {
		eprintln('skip         : ${s}')
	}
	fatal('no endpoint accepted the report')
}

// parse_hex_bytes accepts "05 02", "05,02", "0x05 0x02" or "0502".
fn parse_hex_bytes(s string) ![]u8 {
	clean := s.replace('0x', '').replace('0X', '').replace(',', ' ').replace('\t', ' ').replace('\n',
		' ')
	fields := clean.fields()
	if fields.len == 0 {
		return error('no bytes in "${s}"')
	}

	if fields.len == 1 && fields[0].len > 2 {
		// Allow a contiguous hex string such as "0502".
		v := fields[0]
		if v.len % 2 != 0 {
			return error('odd number of hex digits in "${v}"')
		}
		mut out := []u8{cap: v.len / 2}
		for i := 0; i < v.len; i += 2 {
			out << parse_hex_byte(v[i..i + 2])!
		}
		return out
	}

	mut out := []u8{cap: fields.len}
	for f in fields {
		out << parse_hex_byte(f)!
	}
	return out
}

fn parse_hex_byte(s string) !u8 {
	if s.len == 0 || s.len > 2 {
		return error('"${s}" is not a hex byte')
	}
	mut v := u32(0)
	for c in s {
		mut d := u32(0)
		if c >= `0` && c <= `9` {
			d = u32(c - `0`)
		} else if c >= `a` && c <= `f` {
			d = u32(c - `a`) + 10
		} else if c >= `A` && c <= `F` {
			d = u32(c - `A`) + 10
		} else {
			return error('"${s}" is not a hex byte')
		}
		v = v * 16 + d
	}
	return u8(v)
}

// hex_bytes formats bytes as "05 02 01", the way the Go example's "% X" does.
fn hex_bytes(b []u8) string {
	mut parts := []string{cap: b.len}
	for v in b {
		parts << '${v:02X}'
	}
	return parts.join(' ')
}

@[noreturn]
fn fatal(msg string) {
	eprintln('error: ${msg}')
	exit(1)
}


```

## Tests

```
v test .
```

The unit tests cover the report buffer rules and the `&mi_xx` interface number
parsing; they do not touch hardware.

The enumeration and report paths were also compared against the Go library on the
same machine: `enumerate()` produced the same 4 devices with the same per-collection
usage pages and report lengths (17 collections for the Intel HID device, 5 for the
dongle, 2 for the HIDI2C device and the `045E:0000` device), and the write/feature
attempts failed with the same Windows error codes.

## License

BSD 3-Clause, as the Go original.
