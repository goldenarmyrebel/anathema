"""Check a QEMU WAV capture and guest serial log from the same boot.

Run after QEMU closes the WAV. An afplay exit or a nonempty container
alone cannot establish that the HDA engine emitted audio samples.
"""
import argparse
import array
import json
from pathlib import Path
import re
import sys
import wave


def measure(path):
    with wave.open(str(path), "rb") as stream:
        rate, channels = stream.getframerate(), stream.getnchannels()
        if stream.getsampwidth() != 2 or channels not in (1, 2) or not rate:
            raise ValueError("expected signed 16-bit mono or stereo PCM")
        peaks = [0] * channels
        active = frames = 0
        first = last = None
        while block := stream.readframes(4096):
            if len(block) % (2 * channels):
                raise ValueError("partial PCM frame")
            samples = array.array("h", block)
            if sys.byteorder != "little":
                samples.byteswap()
            for pos in range(0, len(samples), channels):
                loud = False
                for channel in range(channels):
                    value = abs(samples[pos + channel])
                    peaks[channel] = max(peaks[channel], value)
                    loud |= value > 32
                if loud:
                    if first is None:
                        first = frames
                    last = frames
                    active += 1
                frames += 1
        if frames != stream.getnframes():
            raise ValueError("truncated PCM capture")
    return dict(rate=rate, frames=frames, peak=peaks, active_frames=active,
                first_active=first, last_active=last)


def check(path, serial):
    result = measure(path)
    result["engine_started"] = "AnathemaHDA: start, SDCTL" in serial
    result["player_exit"] = [int(x) for x in re.findall(r"Z(?:PING|PLAY)_EXIT=(\d+)", serial)]
    # Ignore isolated clicks. This detects activity, not fidelity or the
    # identity of a recording, and cannot establish hardware playback.
    result["signal"] = result["active_frames"] * 100 >= result["rate"]
    result["passed"] = (result["engine_started"] and result["signal"]
                        and result["player_exit"] == [0] and "panic(cpu" not in serial)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wav", type=Path)
    parser.add_argument("serial", type=Path)
    args = parser.parse_args()
    try:
        result = check(args.wav, args.serial.read_text(errors="replace"))
    except (OSError, EOFError, ValueError, wave.Error) as error:
        parser.error(str(error))
    print(json.dumps(result))
    raise SystemExit(0 if result["passed"] else 1)
