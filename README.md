# FFmpegDotNet.bin

Precompiled FFmpeg binaries for [**FFmpegDotNet**](https://www.nuget.org/packages/FFmpegDotNet/), packed as NuGet packages for Windows and Linux on x64 and ARM64.

> [!WARNING]
> **`FFmpegDotNet.bin.winx64` is deprecated.** Use one of the packages below instead.
> `FFmpegDotNet.bin.lgpl.win64` is the direct replacement (same LGPL build, same `ffmpeg/win-x64/` output folder).
> The last versions of `FFmpegDotNet.bin.winx64` only reference `FFmpegDotNet.bin.lgpl.win64`, so existing projects keep working.

## Packages

| Package | Contents |
|---|---|
| [`FFmpegDotNet.bin.lgpl`](https://www.nuget.org/packages/FFmpegDotNet.bin.lgpl/) | Meta package: all LGPL platform packages |
| [`FFmpegDotNet.bin.gpl`](https://www.nuget.org/packages/FFmpegDotNet.bin.gpl/) | Meta package: all GPL platform packages |
| [`FFmpegDotNet.bin.lgpl.win64`](https://www.nuget.org/packages/FFmpegDotNet.bin.lgpl.win64/) / [`FFmpegDotNet.bin.gpl.win64`](https://www.nuget.org/packages/FFmpegDotNet.bin.gpl.win64/) | Windows x64 → `ffmpeg/win-x64/` |
| [`FFmpegDotNet.bin.lgpl.winarm64`](https://www.nuget.org/packages/FFmpegDotNet.bin.lgpl.winarm64/) / [`FFmpegDotNet.bin.gpl.winarm64`](https://www.nuget.org/packages/FFmpegDotNet.bin.gpl.winarm64/) | Windows ARM64 → `ffmpeg/win-arm64/` |
| [`FFmpegDotNet.bin.lgpl.linux64`](https://www.nuget.org/packages/FFmpegDotNet.bin.lgpl.linux64/) / [`FFmpegDotNet.bin.gpl.linux64`](https://www.nuget.org/packages/FFmpegDotNet.bin.gpl.linux64/) | Linux x64 → `ffmpeg/linux-x64/` |
| [`FFmpegDotNet.bin.lgpl.linuxarm64`](https://www.nuget.org/packages/FFmpegDotNet.bin.lgpl.linuxarm64/) / [`FFmpegDotNet.bin.gpl.linuxarm64`](https://www.nuget.org/packages/FFmpegDotNet.bin.gpl.linuxarm64/) | Linux ARM64 → `ffmpeg/linux-arm64/` |

```bash
dotnet add package FFmpegDotNet.bin.lgpl          # every platform
dotnet add package FFmpegDotNet.bin.lgpl.win64    # only Windows x64
```

The files are copied to `./ffmpeg/{os}-{arch}/` in the build and publish output, where FFmpegDotNet finds them automatically.
Each package contains the shared libraries plus `ffmpeg`, `ffprobe` and `ffplay`.

## Versions

The binaries come from [BtbN/FFmpeg-Builds](https://github.com/BtbN/FFmpeg-Builds/releases) (the `*-shared` builds of the FFmpeg release branches).
Every release branch BtbN builds (currently 9.1 and 8.1) is published, and the package version follows the FFmpeg version:

| FFmpeg build | NuGet version |
|---|---|
| `n9.1-10-g918444b930` (10 commits after the 9.1 tag) | `9.1.0.10` |
| `n8.1.4-3-gdda796fddf` | `8.1.4.3` |

Pin the major/minor you need, e.g. `Version="[8.1,8.2)"` to stay on FFmpeg 8.1.

## How it is built

[`.github/workflows/publish.yml`](.github/workflows/publish.yml) runs monthly on the 1st (and on demand from the Actions tab):

1. Reads BtbN's `checksums.sha256` to find the current release branches, reads each branch's FFmpeg version straight from the zip with HTTP range requests ([`build/ffmpeg-version.py`](build/ffmpeg-version.py), a few hundred KB), and stops there when that version is already on nuget.org.
2. Only for new versions, runs [`build/pack.sh`](build/pack.sh) per branch: downloads the 8 archives (lgpl/gpl × win64/winarm64/linux64/linuxarm64), verifies the checksums, stages the files, and packs 8 platform packages + 2 meta packages (+ the `FFmpegDotNet.bin.winx64` redirect for the newest branch).
3. Pushes them to nuget.org with Trusted Publishing from the same job. Packages are only kept as an artifact (1 day) when the push fails or a manual run turns publishing off.

Build locally (Linux, needs `curl`, `unzip`, `xz`, `patchelf` and the .NET SDK):

```bash
build/pack.sh 9.1 ./nupkgs
```

## License

Each package's license is the `LICENSE.txt` shipped in the BtbN build it was made from (package root and `ffmpeg/{os}-{arch}/`). For the current builds that is the GNU LGPL v3 for the `lgpl` packages and the GNU GPL v3 for the `gpl` packages, because BtbN builds FFmpeg with `--enable-version3`.
