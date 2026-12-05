#!/usr/bin/env python3
"""Print FFMPEG_VERSION of a BtbN .zip build without downloading the whole archive.

Usage: build/ffmpeg-version.py <url-of-zip>

Reads only the zip's central directory and include/libavutil/ffversion.h
via HTTP range requests (a few hundred KB instead of ~80 MB).
"""
import io
import re
import sys
import urllib.request
import zipfile


class HttpRangeFile(io.RawIOBase):
    def __init__(self, url):
        self.url = url
        self.pos = 0
        req = urllib.request.Request(url, headers={"Range": "bytes=0-0"})
        with urllib.request.urlopen(req, timeout=60) as r:
            self.url = r.geturl()  # follow the redirect once, then talk to the blob host directly
            content_range = r.headers.get("Content-Range", "")
            if r.status != 206 or "/" not in content_range:
                raise RuntimeError(f"Server does not support range requests for {url}")
            self.size = int(content_range.rsplit("/", 1)[1])

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, offset, whence=io.SEEK_SET):
        if whence == io.SEEK_SET:
            self.pos = offset
        elif whence == io.SEEK_CUR:
            self.pos += offset
        else:
            self.pos = self.size + offset
        return self.pos

    def read(self, n=-1):
        if n is None or n < 0:
            n = self.size - self.pos
        if n == 0 or self.pos >= self.size:
            return b""
        end = min(self.pos + n, self.size) - 1
        req = urllib.request.Request(self.url, headers={"Range": f"bytes={self.pos}-{end}"})
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
        self.pos += len(data)
        return data

    def readinto(self, b):
        data = self.read(len(b))
        b[: len(data)] = data
        return len(data)


def main():
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    # Buffer reads so zipfile's many small reads become a few range requests.
    f = io.BufferedReader(HttpRangeFile(sys.argv[1]), buffer_size=256 * 1024)
    with zipfile.ZipFile(f) as z:
        name = next(n for n in z.namelist() if n.endswith("include/libavutil/ffversion.h"))
        text = z.read(name).decode()
    m = re.search(r'#define FFMPEG_VERSION "([^"]+)"', text)
    if not m:
        print("FFMPEG_VERSION not found", file=sys.stderr)
        return 1
    print(m.group(1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
