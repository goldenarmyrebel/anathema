#pragma once

inline bool anaZenbookCodec(unsigned codec, unsigned subsystem)
{
    return codec == 0x10ec0294 && subsystem == 0x1df31043;
}

// UM5606WA ALC294 speaker topology. Restrict pin 15 to the two shared
// converters, retaining hardware selector indices even when DAC 06 is first.
inline bool anaOutputConnection(bool zenbook, unsigned node, unsigned source)
{
    return !zenbook || node != 0x15 || source == 2 || source == 3;
}
