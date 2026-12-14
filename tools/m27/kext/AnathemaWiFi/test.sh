#!/bin/bash
# host test of the firmware parser: ./test.sh [file.ucode]
set -e
cd "$(dirname "$0")"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
clang -Wall -Wextra -g -fsanitize=address,undefined fw.c test_fw.c -o "$t/test_fw"
"$t/test_fw" "$@"
# Keep the host-only MT7925 startup fixtures in the default test path.
"${CXX:-clang++}" -std=c++11 -Wall -Wextra -g -fsanitize=address,undefined \
  test_startup.cpp -o "$t/test_startup"
"$t/test_startup"
# Verify the descriptor and capability parsers used by the kernel probe.
"${CXX:-clang++}" -std=c++11 -Wall -Wextra -g -fsanitize=address,undefined \
  test_mediatek.cpp -o "$t/test_mediatek"
"$t/test_mediatek"
# Validate USB HCI fragment reassembly end-to-end with the startup state machine.
"${CXX:-clang++}" -std=c++17 -Wall -Wextra -Werror -g -fsanitize=address,undefined \
  test_usb_event.cpp -o "$t/test_usb_event"
"$t/test_usb_event"
