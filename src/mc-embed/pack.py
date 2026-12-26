#!/usr/bin/env python3
"""Pack a directory tree into a zlib-compressed blob as a C source file."""
import hashlib
import os
import stat
import struct
import sys
import zlib

src, out = sys.argv[1], sys.argv[2]
buf = bytearray()


def entry(kind, mode, rel, data=b""):
    name = rel.encode()
    buf.extend(kind + struct.pack("<II", mode, len(name)) + name)
    buf.extend(struct.pack("<I", len(data)) + data)


if os.path.isdir(src):
    for dirpath, dirnames, filenames in os.walk(src):
        dirnames.sort()
        rel_dir = os.path.relpath(dirpath, src)
        if rel_dir != ".":
            entry(b"d", 0o755, rel_dir)
        for fn in sorted(filenames) + [d for d in dirnames if os.path.islink(os.path.join(dirpath, d))]:
            full = os.path.join(dirpath, fn)
            rel = os.path.normpath(os.path.join(rel_dir, fn))
            st = os.lstat(full)
            if stat.S_ISLNK(st.st_mode):
                entry(b"l", 0o777, rel, os.readlink(full).encode())
            elif stat.S_ISREG(st.st_mode):
                with open(full, "rb") as f:
                    entry(b"f", stat.S_IMODE(st.st_mode), rel, f.read())
buf.append(0)

comp = zlib.compress(bytes(buf), 9)
blob_id = hashlib.sha1(bytes(buf)).hexdigest()[:12]
with open(out, "w") as f:
    f.write("const char mc3ds_blob_id[] = \"%s\";\n" % blob_id)
    f.write("const unsigned int mc3ds_blob_len = %d;\n" % len(comp))
    f.write("const unsigned int mc3ds_blob_raw_len = %d;\n" % len(buf))
    f.write("const unsigned char mc3ds_blob[] = {\n")
    for i in range(0, len(comp), 24):
        f.write(",".join(str(b) for b in comp[i:i + 24]) + ",\n")
    f.write("};\n")
print("packed %d bytes -> %d compressed (id %s)" % (len(buf), len(comp), blob_id))
