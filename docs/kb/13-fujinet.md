# 13 — FujiNet (WiFi SIO peripheral: disks, network, clock, app keys)

Distilled from *The FujiNet Programmer's Guide* for the Atari 8-bit
(`../fujinet-programmers-guide-atari.pdf`, text in
`../_sources/fujinet-programmers-guide-atari.txt`, 44 pages). Everything below
is from that source unless it says **PROJECT** (our own hardware results) or
**UNVERIFIED** (not settled by the guide; check on the real FujiNet first).

Related: [06 — POKEY](06-pokey-audio.md) (SIO serial port, SKCTL/IRQ),
[07 — PIA](07-input-pia.md) (the command line on PBCTL, PROCEED on PACTL),
[08 — OS vectors & CIO](08-os-vectors-cio.md) (SIOV, DCB, HATABS).

## What it is

An ESP32 board with WiFi and an SD slot that plugs into the SIO port and answers
as a whole cluster of SIO devices: 8 disk drives (D1:-D8:), printer, modem, a
clock, and the two devices programs use for networking:

| Device | Bus id (wire) | `DDEVIC` / `DUNIT` | Reached by | What |
|---|---|---|---|---|
| Disk drives | `$31`-`$38` | `$31` / 1-8 | SIO | D1:-D8: (images mounted from host slots) |
| Network | `$71`-`$78` | `$71` / 1-8 | NDEV (`N:`) or SIO | N1:-N8:: TCP, UDP, HTTP, HTTPS, TNFS, FTP, SMB, SSH, TELNET |
| Fuji control | `$70` | `$70` / 1 | SIO only | what CONFIG uses: WiFi, hosts, mounts, app keys, clock, utilities |
| Clock (APETime) | `$45` | `$45` / 1 | SIO only | time of day, several formats |

The OS sends `DDEVIC + DUNIT - 1` as the wire id, so N3: is `DDEVIC $71`,
`DUNIT 3` -> `$73`. Code that builds its own command frame (as our `vbxe/sio.s`
does) writes the wire id directly.

Two ways in:
- **High road**: the NDEV handler (`N:` in HATABS, ~1 KB, loaded as
  `AUTORUN.SYS`/`NDEV.COM`; on every DOS image at apps.irata.online). CIO
  `OPEN`/`GET`/`PUT`/`STATUS`/`XIO`. Network device only. Its buffers are 128
  bytes each (a single read <= 127). DOS 2.x DUP overwrites it.
- **Low road**: the SIO bus directly: fill the DCB at `$0300` and call SIOV
  `$E459`, or (PROJECT) clock the frame out ourselves. Reaches every device.

## The SIO transaction (DCB and handshake)

| Addr | Name | Holds |
|---|---|---|
| `$0300` | DDEVIC | device id (`$31` disk, `$70` Fuji, `$71` network, `$45` clock) |
| `$0301` | DUNIT | unit / channel |
| `$0302` | DCOMND | command byte |
| `$0303` | DSTATS | in: direction (`$40` device->Atari, `$80` Atari->device, `$00` none); out: result |
| `$0304/05` | DBUFLO/HI | payload buffer |
| `$0306` | DTIMLO | timeout in seconds (the guide uses `$1F`) |
| `$0308/09` | DBYTLO/HI | payload length |
| `$030A/0B` | DAUX1/2 | auxiliary bytes |

Wire handshake: 5-byte command frame (id, command, aux1, aux2, checksum) with
the command line asserted -> `ACK $41` or `NAK $4E` -> payload (with its own
checksum) in the direction asked -> `COMPLETE $43` or `ERROR $45`. A data frame
sent by the Atari is acknowledged again before COMPLETE.

DSTATS after SIOV: `1` ok, `138` timeout (nothing answered), `139` NAK, `143`
checksum, `144` device error -> issue the network STATUS and read byte 3.

**PROJECT (2026-11-17, SUBCART with SIO cable, 14 MHz, our polled SIO in
`vbxe/sio.s`):** the command line must go high ~0.75 ms after the checksum's
stop bit (the SIO window 650-950 us; ~1.1 ms got NAK). Altirra accepts both, so
SIO timing is only proven on hardware. The FujiNet has not been tested with our
code yet.

## Network device (`$71`-`$78`)

| Cmd | Char | Dir | Operation | Parameters |
|---|---|---|---|---|
| `$4F` | O | `$80` | open | payload = 256-byte device spec `Nx:SCHEME://host[:port]/path` (EOL-terminated, padded); aux1 mode, aux2 translation |
| `$43` | C | `$00` | close | always close what you opened |
| `$52` | R | `$40` | read | count in aux1/aux2 (low/high) and DBYT; never more than waiting |
| `$57` | W | `$80` | write | count in aux1/aux2 and DBYT |
| `$53` | S | `$40` | status, 4 bytes | +0/1 bytes waiting, +2 connected (1/0), +3 error (1 ok, 136 EOF, else Appendix A) |
| `$50` | P | `$00` | JSON parse the document read | |
| `$51` | Q | `$80` | JSON query: payload = path (`/a/b/0`); the value is then readable | aux2 translation |
| `$FC` | | `$00` | channel mode | aux2 0 protocol, 1 JSON |
| `$54` | T | `$00` | translation | aux2 0 none, 1 CR, 2 LF, 3 CR/LF |
| `$5A` | Z | `$00` | PROCEED interrupt rate | ms in aux1/aux2 |
| `$FD`/`$FE` | | `$80` | username / password (FTP, SMB) | before open |
| `$20 $21 $23 $24` | ` ! # $` | `$80` | rename (`from,to`) / delete / lock / unlock | spec payload |
| `$2A $2B $2C` | `* + ,` | `$80` | mkdir / rmdir / chdir | spec payload |
| `$30` | 0 | `$40` | get current directory | |
| `$41`/`$63` | A / c | `$00` | TCP accept / drop client | listening channel |
| `$44`/`$72` | D / r | `$80`/`$40` | UDP set destination / get last sender | |
| `$FF` | | `$40` | inquire a command's direction | aux1 = command; reply `$00`/`$40`/`$80`/`$FF` unknown |

Open modes (aux1): `4` read, `6` directory, `8` write, `9` append, `12`
read/write, `13` HTTP POST, `5` HTTP DELETE. Translation (aux2): `0` binary, `1`
CR, `2` LF, `3` CR/LF (Atari EOL is `$9B`).

Data arrival is signalled on the SIO PROCEED line (vector VPRCED `$0202`,
enabled through PACTL `$D302`); polling STATUS works without it.

## Fuji control device (`$70`, unit 1)

Small arguments in aux1/aux2, bulk data in the payload.

| Cmd | Operation | Notes |
|---|---|---|
| `$FD` / `$FC` | WiFi scan / get result n | count 1 byte; result 33 bytes (32 SSID + signed RSSI) |
| `$FB` / `$FE` | set / get SSID+password | 32 + 64 bytes; aux1 1 = store |
| `$FA` | WiFi status | 1 byte: 3 connected, 6 not |
| `$E8` | adapter config | SSID 32, hostname 64, IP/gw/mask/DNS 4 each, MAC 6, BSSID 6, firmware 15 |
| `$F4` / `$F3` | read / write host slots | 8 x 32 bytes |
| `$F2` / `$F1` | read / write device slots | 8 x 38: host slot, mode (1 R, 2 RW), 36-byte name |
| `$F9` / `$E6` | mount / unmount host | aux1 host slot |
| `$F8` / `$E9` | mount / unmount image | aux1 disk slot, aux2 1 RO / 2 RW |
| `$D7` | mount all | |
| `$E2` / `$A0+n` | set / get device filename | |
| `$E7` | new blank disk image | header: sectors (2), sector size (2), host slot, disk slot, 256-byte name |
| `$F7 $F6 $F5` | open / read entry / close directory | `$7F` first byte = end |
| `$E5` / `$E4` | get / set directory position | |
| `$DC` | **app key open** | payload: creator id (2, low first), app id (1), key id (1), mode (0 read, 1 write) |
| `$DE` | **app key write** | length in aux1/aux2, up to **64 bytes** |
| `$DD` | **app key read** | reply: 2-byte length + data |
| `$DB` | app key close | |
| `$D2` | get time | 7 bytes: century, year, month, day, hour, minute, second |
| `$D3` / `$BB` | random (4 bytes) / GUID (36 chars) | |
| `$EB` / `$E3` | set SIO baud (index 0 = 19200 ... 6 = 921600) / HSIO index | |
| `$C8 $C7 $C6 $C5 $C2` | hash (MD5 / SHA-1 / SHA-256 / SHA-512) | input, compute, length, output, clear |
| `$D0-$CD`, `$CC-$C9` | Base64 encode / decode | |
| `$BC-$BF` | QR code | |
| `$FF` | reset the FujiNet | |

Clock device `$45`: `$93` APETime binary (DD MM YY HH MM SS), `$41` Atari
binary, `$49` ISO-8601 local string, `$5A` ISO-8601 UTC, `$50` ProDOS, `$99`
set time zone.

## FujiNet error codes (network STATUS byte 3, or after DSTATS 144)

| Code | Meaning | Code | Meaning |
|---|---|---|---|
| 1 | success | 200 | connection refused |
| 136 | end of file | 201 | network unreachable |
| 144 | general device error | 202 | socket timeout |
| 146 | not implemented | 203 | network down (WiFi) |
| 151 | file exists | 204 | connection reset |
| 162 | no space | 207 | not connected |
| 165 | invalid device spec | 208 | server not running |
| 167 | access denied | 212 | bad user / password |
| 170 | file not found / HTTP 404 | 213 | cannot parse JSON |
| | | 255 | no buffers |

## Notes for this project

- Our game runs before / without the OS's SIO setup and owns the machine, so the
  low road with our own frame code (`vbxe/sio.s`, bank `$29`) is the only road:
  NDEV and SIOV are not available. Every FujiNet device is just another wire id
  for the same frame code.
- `sio.s` today moves 128-byte sector frames; the network OPEN needs a
  256-byte payload and READ/WRITE variable lengths: an extension, not a rewrite.
- A scores record fits an **app key** (64 bytes) for local per-FujiNet storage;
  a shared online table would go over the Network device (HTTP(S) GET/POST and
  the JSON query). See PROJECT.md "Ideas for the future".
- **PROJECT**: our polled SIO at 14 MHz (variant B timing) reads 2,262 x 256-byte
  sectors from a real FujiNet at 19,200 baud with 0 errors (1,687 bytes/s, 91% of
  the line rate), F1 / F1b, 2026-11-19.
- **HSIO, from the FujiNet firmware source** (`lib/bus/sio/sio.cpp` / `sio.h`,
  github.com/FujiNetWIFI/fujinet-firmware, read 2026-11-19; not in the guide):
  - The disk device answers `$3F` with its HSIO index (1 byte); 40 when HSIO is off.
  - HSIO baud = `1773447 / (2 x (index + 7))` (ESP32 build: `x 10 / (10 x 2 x (index + 7) + 3)`),
    so **the index is the POKEY divisor** (AUDF3, AUDF4 = 0, AUDCTL `$28`): index 40 = `$28` = 19,200.
  - The FujiNet never switches speed after a good command. It **toggles** standard <-> HSIO
    after `COMMAND_FRAME_SPEED_CHANGE_THRESHOLD` = **2** command frames with a bad checksum;
    on the ESP32 build the counter is **not** reset by a good frame (so any 2 bad frames, even
    far apart, toggle it).
  - From COMPLETE to the data frame at high speed: `DELAY_HSIO_DATA` = 1000 us.
- **PROJECT** (F1b, real FujiNet, XLOS816A): after the OS boot the FujiNet is at its HSIO
  speed (the OS evidently used HSIO). Our 19,200 frames then cost exactly 2 silent NO ACKs
  (the toggle) at index 6 / 9; at index 3 they are never seen as frames and it never toggles.
  A loader must use the drive's HSIO divisor (ask `$3F` through the OS while it still runs),
  and on silent NO ACKs keep trying, alternating speeds.
