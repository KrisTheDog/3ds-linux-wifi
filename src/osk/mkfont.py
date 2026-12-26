#!/usr/bin/env python3
"""Generate font8x8.h for osk from the kernel's lib/fonts/font_8x8.c (GPL-2.0)."""
import re
import sys

src = open(sys.argv[1]).read()
body = src.split("{ 0, 0, FONTDATAMAX, 0 }, {", 1)[1]
vals = re.findall(r"0x([0-9a-fA-F]{2}),", body)
if len(vals) != 2048:
    sys.exit("unexpected font data size: %d" % len(vals))
with open(sys.argv[2], "w") as f:
    f.write("/* 8x8 console font, generated from Linux lib/fonts/font_8x8.c (GPL-2.0) */\n")
    f.write("static const unsigned char font8x8[256][8] = {\n")
    for c in range(256):
        f.write("\t{" + ",".join("0x" + v for v in vals[c * 8:c * 8 + 8]) + "},\n")
    f.write("};\n")
