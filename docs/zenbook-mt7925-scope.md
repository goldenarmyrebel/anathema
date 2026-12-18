# MT7925 Wi-Fi on Anathema: scope

Status 2026-12-18: nothing of this runs. On the native 26C62 boot of the Zenbook S16 (UM5606WA) macOS had no Wi-Fi
interface, as expected: the card is PCI 14c3:7925 (MediaTek MT7925, Wi-Fi 7, 2x2), and no backend in the image matches it.
Bluetooth is a different chip (USB 13d3:3608) and a separate job.

## What exists
- `AnathemaWiFi` front ends (`AnxWiFi80211`, a real IO80211 interface; `AnathemaWiFi`, an Ethernet-style fallback) and the
  `wifi_backend.h` interface they drive: scan, join, tx/rx as Ethernet frames, keys, a built-in WPA2-PSK supplicant.
  Tested on emulated Intel AX200 only.
- An MT76 backend (`src/mt76`, 3,141 lines in `Mt76Backend.cpp`) for MT7921 and MT7922 (connac2). Tested on emulated cards only.
- Offline MT7925 pieces in `tools/m27/kext/AnathemaWiFi`: firmware pair pinned (patch 188,192 bytes, RAM code 1,391,224
  bytes, linux-firmware 15110556531b), `mt7925_preflight.py`, `mt7925_download.h` (patch semaphore, chunked transfer, failure
  handling, host-tested at 314 chunk boundaries). None of it is connected to the kext or run on the card.

## What MT7925 is not
It is connac3, not connac2, so the MT7921 backend cannot be switched on by adding an ID. The pieces that differ (from the
Linux mt76 driver, not yet read against this repository's code; check each file's own licence header before using any of it):
1. **Register map and DMA.** A different WFDMA and chip-address window layout (the BAR0 remap tables, `mt76_regs.h`), a
   different ring set, and different reset and power-up (WFSYS and CONN_INFRA).
2. **Descriptors.** Different TX descriptor (TXD) and RX descriptor formats, so `mt76_air.c` does not apply as it is.
3. **MCU commands.** MT7925 talks to its firmware through the "unified" command set (UNI_CMD) with TLV payloads; MT7921 uses
   the older commands. Scan, channel, station, BSS, key and power commands are all different. This is the largest block.
4. **Firmware download.** Patch then RAM code over the MCU ring; the semaphore part is written (`mt7925_download.h`), the
   region and TLV parts are not.
5. **Wi-Fi 7 itself.** Association can stay at Wi-Fi 6 rates (HE) to start with; EHT and multi-link are not needed for a first working link.
6. **Power.** Runtime power states (L0s/L1, deep sleep of the MCU) must be off at first, or the card goes away mid-scan.

## Progress
- Step 1 code is written: `tools/m27/kext/AnathemaMT7925Probe` (config space, PCIe link and 17 read-only BAR0 dwords; boot-args
  `anmt7925probe=1|2`). Host test passes under ASan/UBSan and the kext links against the 26C60 kernel and IOPCIFamily; it has not run
  on the card. In the portable recipe: `M27_LAPTOP=1 M27_ZENBOOK_PROBES=1`.

- Step 2 code is written: `tools/m27/kext/AnathemaMT7925/mt7925_hw.h` (BAR0 address map and remap, WFSYS reset, DMA disable and enable, ported from Linux
  6.18.67 under ISC) with `test_mt7925_hw.cpp`, which runs it on a register model under ASan/UBSan and checks the write order,
  the 50 ms and 500 ms waits and the timeouts. Ring descriptors and the queue memory are not written yet. Not run on the card.

- Step 4, the frame part: `tools/m27/kext/AnathemaMT7925/mt7925_mcu.h` builds command frames (unified and plain, the firmware-scatter exception, the
  4-bit sequence) and reads answers (44-byte event header, status of the patch and unified commands), ported from Linux 6.18.67 (ISC),
  with `test_mt7925_mcu.cpp` checking every offset. The command ring itself (queue 15 to the firmware, event ring) and the TLV
  payloads of the commands are not written. Not run on the card.

- Step 2, the ring part: `tools/m27/kext/AnathemaMT7925/mt7925_rings.h` (queue numbers and sizes, the 16-byte descriptor, ring init, post, kick, TX reclaim and
  RX receive; 32-bit addresses, so ring and buffer memory must be below 4 GiB) with `test_mt7925_rings.cpp`. Also fixed in `mt7925_hw.h`: the
  MT7925's interrupt mask has no second firmware RX ring. Not run on the card.

- Bring-up kext: `tools/m27/kext/AnathemaMT7925` (headers moved there from AnathemaWiFi/src/mt7925; `mt7925_bringup.h` has the own/identity/reset/interrupt
  order, host-tested) builds (38,544 bytes, no missing symbols against the 26C60 kernel and IOPCIFamily). Recipe: `M27_MT7925_BRINGUP=1`; boot-arg
  `anmt7925bringup=1` or `2`. Compile check only; it loads no firmware.

- Step 3, the file part: `tools/m27/kext/AnathemaMT7925/mt7925_fwimage.h` parses the patch file (96-byte header, 64-byte sections, big endian) and the RAM file (data,
  then the 40-byte region table, then the 36-byte trailer) into the `Region` lists that `AnathemaWiFi/mt7925_download.h` walks, and builds the payloads of the five
  download commands (patch semaphore, init download with its PATCH_START or TARGET_ADDRESS_LEN choice, patch finish, firmware start), ported from Linux 6.18.67 (ISC).
  `test_mt7925_fwimage.cpp` builds synthetic images, checks every offset, the NON_DL and entry-address rules, and that the parsed lists pass `validate()`; it also
  runs truncated and altered headers under ASan/UBSan. Not run on the card, no real firmware file used (the pinned pair is not in the repository).

  `mt7925_fwmcu.h` is the adapter between `mt7925_download.h` and a transport (send a command, get the firmware's status): `test_mt7925_fwmcu.cpp` runs a fake card
  through the whole download and checks the command order, the payloads, the 4096-byte chunks, and that a refused semaphore, a failed chunk, a failed patch finish, a failed
  release or a refused start each stop where they should (the semaphore is always given back; RAM never starts after a failure). Still missing for step 3: the transport
  on the real command ring, and a way to get the two files into the kext.

## Steps, each with a way to check it
1. **Native read-only probe** (needs one boot): map BAR0, read the chip ID and revision, the ROM/firmware state, the
   WFDMA registers; no writes. Extends `AnathemaRadeonProbe`'s approach. Output: a log. This tells us whether the address
   windows are what the tables say.
2. **Reset and DMA bring-up** with rings but no firmware; check the engine idles. Host test of the ring code under ASan.
3. **Firmware download** (patch, then RAM), check the "firmware is up" status. First point where a wrong register can hang the box.
4. **MCU command channel**: one UNI command in, one event out (get firmware version, MAC address from EEPROM or OTP).
5. **Scan**: results in the existing front end's scan list. First thing a user can see.
6. **Join, open then WPA2-PSK** with the existing supplicant, then DHCP and ping.
7. Wi-Fi 6 rates, 5 GHz and 6 GHz, power save, error recovery, sleep and wake.

Steps 2, 4 and 5 can be written and host-tested as local code; steps 1, 3 and 6 need the real card. Honest size: steps
1 to 5 are a few weeks of careful work and several native boots, and a wrong write in step 2 or 3 can hang the laptop (not damage it).

## Needed from the person
Native boots with the probe (step 1) and later the backend; USB or Ethernet to move logs; nothing on the Windows disk.
Meanwhile a USB Wi-Fi dongle or USB Ethernet on a supported chip is the quick way to be online on macOS.
