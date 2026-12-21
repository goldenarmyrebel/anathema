# Build payload for the ASUS Zenbook S16 (UM5606WA)

The redistributable firmware and the build scripts used to build the macOS
27.3 (26C62) test images for this laptop with Anathema.

This branch has no shared history with the code branches. It is not part of any
pull request and is not meant to be merged. `fetch_firmware.py` and the kext
build scripts can also get the firmware straight from linux-firmware.

## Firmware

Every file is unmodified and byte for byte the file of the same name in
[linux-firmware](https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git). They were checked by hash against
commit `c46910a4cbd8332ac45205424c5383dfbcb99ac5` (tag `20261124`), except the MT7925 Bluetooth file, which is newer than that
tag and was checked against `69bc1ab24120d05e10f9a223f7ef49a517d0cbf1`. That commit has newer MediaTek Wi-Fi files than these.
`tools/m27/zenbook-s16/fetch_firmware.py` in [#348](https://github.com/summythq/anathema/pull/348) downloads and checks them.

The licence texts are in `licenses/`, with the matching entries of
linux-firmware's `WHENCE` in `licenses/WHENCE.excerpt`. The licences allow
redistribution in unmodified binary form; they are not open source licences,
and they do not cover the rest of this repository.

| file | size | linux-firmware path | licence | sha256 |
| --- | ---: | --- | --- | --- |
| `firmware/amdgpu/gc_11_5_0_imu.bin` | 132352 | `amdgpu/gc_11_5_0_imu.bin` | LICENSE.amdgpu | `469add57cafead90ab1953d6039cd8e39bc50dfd78aa5fd78f019ccf66a0af41` |
| `firmware/amdgpu/gc_11_5_0_me.bin` | 263424 | `amdgpu/gc_11_5_0_me.bin` | LICENSE.amdgpu | `338019a1fcdab39729e3f492ffc9f5970c2c81b12c8a4f431494ca28cfdadedf` |
| `firmware/amdgpu/gc_11_5_0_mec.bin` | 268160 | `amdgpu/gc_11_5_0_mec.bin` | LICENSE.amdgpu | `5e022bae6638967d82e2b1077e3024f52bc83b3cb850aa31fba51469c7517c4c` |
| `firmware/amdgpu/gc_11_5_0_mes1.bin` | 238560 | `amdgpu/gc_11_5_0_mes1.bin` | LICENSE.amdgpu | `c0ae823eb2f3801ba4f0115ff79711ed90a21e224a1f6b430b65ff5496f4225f` |
| `firmware/amdgpu/gc_11_5_0_mes_2.bin` | 266944 | `amdgpu/gc_11_5_0_mes_2.bin` | LICENSE.amdgpu | `f1ba70e8f45f0f1eb1c5a450b766adf5fc4f772c255d49a64682a6577153f5db` |
| `firmware/amdgpu/gc_11_5_0_pfp.bin` | 263424 | `amdgpu/gc_11_5_0_pfp.bin` | LICENSE.amdgpu | `82ccf0265d841351183b011a79422799431f0c11f6d11165d64d7dfe404bda31` |
| `firmware/amdgpu/gc_11_5_0_rlc.bin` | 166528 | `amdgpu/gc_11_5_0_rlc.bin` | LICENSE.amdgpu | `0dc8b6ef5530a4a53938c8baa0d49cd458607d95233237859fa98d44feb3e985` |
| `firmware/amdgpu/psp_14_0_0_ta.bin` | 254976 | `amdgpu/psp_14_0_0_ta.bin` | LICENSE.amdgpu | `f4a2687e1cd940b016e308bc87b9b840f845526d9ef21147416d89c1c72a7944` |
| `firmware/amdgpu/psp_14_0_0_toc.bin` | 2560 | `amdgpu/psp_14_0_0_toc.bin` | LICENSE.amdgpu | `da82e510ba90b3939656ecd2092870e5eef1c1b71ad2a4b776bc9e57bae1f05f` |
| `firmware/amdgpu/sdma_6_1_0.bin` | 34560 | `amdgpu/sdma_6_1_0.bin` | LICENSE.amdgpu | `85f9f3714de68eee74cdf4852d709bc36a5c73a00e943b707bc2ce10d6b7bab4` |
| `firmware/amdgpu/vcn_4_0_5.bin` | 403856 | `amdgpu/vcn_4_0_5.bin` | LICENSE.amdgpu | `4481b9b377bc7c06727032b826456f3e8b9f896792c696de77f9bf8018b164c9` |
| `firmware/amdgpu/vpe_6_1_0.bin` | 25984 | `amdgpu/vpe_6_1_0.bin` | LICENSE.amdgpu | `10a900e43e8633bc1ebe03d2d88f9b3e2f96a43c1961b190023fa1d26423a41a` |
| `firmware/cirrus/CS35L56_Rev3.11.16.wmfw` | 31996 | `cirrus/cs35l56/CS35L56_Rev3.11.16.wmfw` | LICENSE.cirrus | `12c6d4fe63dc6a471473182dfdb72b1a91092e62db0038c48d9676d9566eff58` |
| `firmware/cirrus/cs35l56-b0-dsp1-misc-10431df3-amp1.bin` | 8240 | `cirrus/cs35l56-b0-dsp1-misc-10431df3-amp1.bin` | LICENSE.cirrus | `c5559352d13bf29f1aacbcc716e825f51378531cc009a8e6318fe36c69d5e775` |
| `firmware/cirrus/cs35l56-b0-dsp1-misc-10431df3-amp2.bin` | 8248 | `cirrus/cs35l56-b0-dsp1-misc-10431df3-amp2.bin` | LICENSE.cirrus | `be94f01fe3cfce0733f774a30200938593f9eb2f71a46884849461f56b0a5380` |
| `firmware/cirrus/cs35l56-b0-dsp1-misc-10431df3-amp3.bin` | 8248 | `cirrus/cs35l56-b0-dsp1-misc-10431df3-amp3.bin` | LICENSE.cirrus | `e1b8177f7bfb6674d1167034bbb44f2a9390b1d050f03f5ae219a748c1f9425f` |
| `firmware/cirrus/cs35l56-b0-dsp1-misc-10431df3-amp4.bin` | 8236 | `cirrus/cs35l56-b0-dsp1-misc-10431df3-amp4.bin` | LICENSE.cirrus | `e4f1326f08bd5c815904cf42b70f1de28c4199f8b67f5c6c0bd5b8a98d32f1a1` |
| `firmware/mediatek/mt76/WIFI_MT7922_patch_mcu_1_1_hdr.bin` | 137632 | `mediatek/WIFI_MT7922_patch_mcu_1_1_hdr.bin` | LICENCE.mediatek | `5356256c3a361ce6a06165f67cb01b55aecaac0e2f8d2d9cbde6312c4cf1a91c` |
| `firmware/mediatek/mt76/WIFI_MT7925_PATCH_MCU_1_1_hdr.bin` | 188192 | `mediatek/mt7925/WIFI_MT7925_PATCH_MCU_1_1_hdr.bin` | LICENCE.mediatek | `67ff85f1a39d1a100a51abd8e2a26edd2f198d7052514b6b8981948b231e5016` |
| `firmware/mediatek/mt76/WIFI_MT7961_patch_mcu_1_2_hdr.bin` | 92192 | `mediatek/WIFI_MT7961_patch_mcu_1_2_hdr.bin` | LICENCE.mediatek | `a276c06c2b772adb50b86639d33c82824ff4c21d617feb78caea74c040b873f6` |
| `firmware/mediatek/mt76/WIFI_RAM_CODE_MT7922_1.bin` | 1233748 | `mediatek/WIFI_RAM_CODE_MT7922_1.bin` | LICENCE.mediatek | `ae4dab06cc1849682e254fe97183ed093c51382baca9b3f8a00fd6809ab71884` |
| `firmware/mediatek/mt76/WIFI_RAM_CODE_MT7925_1_1.bin` | 1390712 | `mediatek/mt7925/WIFI_RAM_CODE_MT7925_1_1.bin` | LICENCE.mediatek | `329c0e27f780550789e4eba47452731b1723f69f9e67f525d0e50bf3cd2978ac` |
| `firmware/mediatek/mt76/WIFI_RAM_CODE_MT7961_1.bin` | 792036 | `mediatek/WIFI_RAM_CODE_MT7961_1.bin` | LICENCE.mediatek | `b94217a951518a9c14095765f367bc5dd7698f2dc033941d6f18fc2ebd6a2ab9` |
| `firmware/mediatek/mt7925/BT_RAM_CODE_MT7925_1_1_hdr.bin` | 448559 | `mediatek/mt7925/BT_RAM_CODE_MT7925_1_1_hdr.bin` | LICENCE.mediatek | `0216cdfa5661c35497b416e71cf308aadce42fedb66a2acc5a83ac103ec3b6f9` |

## How the builds use it

| input | used by |
| --- | --- |
| `firmware/amdgpu/` | `AnathemaRadeon/build.py`, `FIRMWARE=<dir> RADEON_CHIPS=strix REQUIRE_FIRMWARE=1` (`FW_SETS["strix"]` lists the 12 files) |
| `firmware/cirrus/` | `AnathemaI2CHID/build.sh`, `M27_AMP_FW_DIR=<dir>` |
| `firmware/mediatek/mt76/` | `AnathemaWiFi`, `MT76_FW_DIR=<dir>` |
| `firmware/mediatek/mt7925/` | `AnathemaBT` |

The Wi-Fi kext build also wants `IWL_FW_DIR`. Those are Intel iwlwifi files, the
Zenbook does not use them, and they are left out here. Take them from
linux-firmware.

## Boot arguments

`boot-args/xargs-beta1.txt` is the argument file of the image `stick-next66`.
`boot-args/xargs-60hz.txt` is the same file without `an120hz=drr`. That
switch is experimental: a locked 120 Hz window left the panel black in every
test. Replace `@BOOT_UUID@` with the UUID of your own boot volume.

## Scripts

These are the working scripts as they were run, kept as a record. They are not a
one-command build: they expect a finished Anathema tree, a kernel debug kit and
the earlier build outputs, none of which are here. The numbered `build_next*.sh`
scripts are successive test images; several edit source files that already hold
the change by now.

Machine paths were replaced. Set them before running anything:

| placeholder | meaning |
| --- | --- |
| `@BUILD_HOME@` | Linux home directory with the build trees |
| `@EVIDENCE@`, `@EVIDENCE_WIN@` | output folder, as a WSL path and as a Windows path |
| `@BUILD_USER@` | user that owns the output |
| `@SSD_SERIAL@` | serial number of the test SSD |
| `@BOOT_UUID@` | UUID of the boot volume |

**`update60_wsl.sh`, `ssd_update60_wsl.ps1`, `update44_metal.sh` and
`install_vcn_only.*` write to a physical disk.** They pick it by size and serial number.
Read them and check both before use; a wrong value can destroy data.

## Left out

Nothing from Apple is here: no macOS files, caches, installers or SDK. Also left
out: disk images, built kexts and other binaries we built, and logs.
