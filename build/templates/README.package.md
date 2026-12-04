# @PACKAGE_ID@

@SUMMARY@

* FFmpeg version: `@FFMPEG_VERSION@` (release branch @BRANCH@)
* Source build: [BtbN/FFmpeg-Builds](https://github.com/BtbN/FFmpeg-Builds/releases) (`@ASSETS@`)
* License: @LICENSE_NAME@, see `LICENSE.txt` (taken unchanged from the BtbN build)

These packages are meant to be used with [FFmpegDotNet](https://www.nuget.org/packages/FFmpegDotNet/).
The native files are copied to `./ffmpeg/{os}-{arch}/` (for example `ffmpeg/win-x64/` or `ffmpeg/linux-arm64/`) in your build output, where FFmpegDotNet finds them automatically.

## Packages

| Package | Contents |
|---|---|
| `FFmpegDotNet.bin.lgpl` | All LGPL packages below |
| `FFmpegDotNet.bin.gpl` | All GPL packages below |
| `FFmpegDotNet.bin.{lgpl,gpl}.win64` | Windows x64 |
| `FFmpegDotNet.bin.{lgpl,gpl}.winarm64` | Windows ARM64 |
| `FFmpegDotNet.bin.{lgpl,gpl}.linux64` | Linux x64 |
| `FFmpegDotNet.bin.{lgpl,gpl}.linuxarm64` | Linux ARM64 |

Reference a meta package (`FFmpegDotNet.bin.lgpl` or `FFmpegDotNet.bin.gpl`) to get every platform, or only the platform packages you ship.

Project: https://github.com/Pascal-Krenckel/FFmpegDotNet.bin.winx64
