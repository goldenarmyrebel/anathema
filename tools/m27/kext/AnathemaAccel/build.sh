#!/bin/bash
# builds AnathemaAccel.kext (x86_64) against the SDK's Kernel.framework headers
set -e
cd "$(dirname "$0")"
SDK=$(xcrun --sdk macosx --show-sdk-path); H=$SDK/System/Library/Frameworks/Kernel.framework/Headers
F="-arch x86_64 -mkernel -fno-builtin -nostdinc -I$H -DKERNEL -DKERNEL_PRIVATE -DAPPLE -DNeXT -mmacosx-version-min=12.0 -O2 -Wall"
if [ "${ANATHEMA_VIRTIO_DIAGNOSTIC:-0}" = 1 ]; then
    F="$F -DANATHEMA_VIRTIO_DIAGNOSTIC"
fi
clang++ $F -fapple-kext -std=gnu++17 -fno-rtti -fno-exceptions -c AnathemaAccel.cpp -o a.o
clang++ $F -fapple-kext -std=gnu++17 -fno-rtti -fno-exceptions -Wno-unused-parameter -c AnathemaGA.cpp -o g.o
clang $F -c info.c -o i.o
clang $F -c kmod_glue.c -o k.o
clang++ -arch x86_64 -mmacosx-version-min=12.0 -nostdlib -Xlinker -kext -Xlinker -export_dynamic a.o g.o i.o k.o -o AnathemaAccel
rm -rf AnathemaAccel.kext && mkdir -p AnathemaAccel.kext/Contents/MacOS
cp Info.plist AnathemaAccel.kext/Contents/ && cp AnathemaAccel AnathemaAccel.kext/Contents/MacOS/
if [ "${ANATHEMA_VIRTIO_DIAGNOSTIC:-0}" = 1 ]; then
    plutil -insert IOKitPersonalities.AnathemaVirtioDiagnostic -json \
        '{"CFBundleIdentifier":"net.summyt.anathema.accel","IOClass":"AnathemaVirtioDiagnostic","IOProviderClass":"IOPCIDevice","IOPCIMatch":"0x10501af4","IOPCIClassMatch":"0x03800000&0xffffff00"}' \
        AnathemaAccel.kext/Contents/Info.plist
fi
