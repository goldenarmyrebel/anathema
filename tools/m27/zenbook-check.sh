#!/bin/sh
# Read-only native checks. No elevated privileges or network traffic required.
set -u
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
if [ "$(uname -s)" != Darwin ]; then
    echo "Run this check from the booted Zenbook in macOS." >&2
    exit 1
fi

echo "Processor and memory counts"
for name in hw.physicalcpu hw.logicalcpu hw.activecpu hw.memsize; do
    value=$(sysctl -n "$name" 2>/dev/null) || value=unavailable
    printf '%s = %s\n' "$name" "$value"
done
echo "Relevant boot switches"
sysctl -n kern.bootargs 2>/dev/null | tr ' ' '\n' |
    grep -E '^(cpus|maxmem|anfb|anzenpipe)=[0-9]+$' || echo "No matching switches visible"

echo "Attached services (presence alone does not prove hardware acceleration)"
for service in AnathemaGA AnathemaAGDC IOFramebuffer; do
    if tree=$(ioreg -r -c "$service" -d 1 2>/dev/null); then
        if [ -n "$tree" ]; then
            printf '%s\n' "$tree" | grep '<class ' | head -n 6
        else
            printf '%s absent\n' "$service"
        fi
    else
        printf '%s unavailable\n' "$service"
    fi
done
echo "Display and Metal reporting"
system_profiler SPDisplaysDataType 2>/dev/null |
    grep -Ei 'Chipset Model|Metal|Resolution|VRAM|Vendor' || echo "No display details available"
echo "Wi-Fi interfaces reported by macOS"
if ports=$(networksetup -listallhardwareports 2>/dev/null); then
    printf '%s\n' "$ports" | awk '
        /^Hardware Port:/ { wifi = ($0 ~ /Wi-Fi|AirPort/) }
        wifi && /^Device:/ { print $2; found=1 }
        END { if (!found) print "No Wi-Fi port reported" }'
else
    echo "Hardware port list unavailable"
fi
echo "Recent driver messages visible to this account"
dmesg 2>/dev/null | grep -E 'AnathemaWiFi: MT7925|AnathemaMediaTekBT:|anathema-dp: (transaction|scanout)|anathema-ga: start on' |
    tail -n 20
