#!/usr/bin/env bash
# Builds the FFmpegDotNet.bin.* NuGet packages for one FFmpeg release branch
# from the latest BtbN/FFmpeg-Builds autobuild.
#
# Usage: build/pack.sh <branch> <output-dir> [--legacy]
#   <branch>      FFmpeg release branch as named by BtbN, e.g. 9.1 or 8.1
#   <output-dir>  where the .nupkg files are written
#   --legacy      also pack the deprecated FFmpegDotNet.bin.winx64 redirect package
#
# Requirements: bash, curl, sha256sum, unzip, tar/xz, patchelf, dotnet SDK.
# Environment:
#   BTBN_BASE_URL  release download base (default: BtbN "latest" release)
#   WORK_DIR       scratch directory (default: a new temp directory)

set -euo pipefail

if [[ $# -lt 2 ]]; then
  sed -n '2,15p' "$0"
  exit 2
fi

BRANCH="$1"
OUT="$(realpath -m "$2")"
LEGACY="${3:-}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATES="$ROOT/templates"
BASE_URL="${BTBN_BASE_URL:-https://github.com/BtbN/FFmpeg-Builds/releases/download/latest}"
WORK="${WORK_DIR:-$(mktemp -d)}"
REPO_URL="https://github.com/Pascal-Krenckel/FFmpegDotNet.bin.winx64"
AUTHORS="Pascal Krenckel"

[[ "$BRANCH" =~ ^[0-9]+\.[0-9]+$ ]] || { echo "Invalid branch '$BRANCH' (expected e.g. 9.1)" >&2; exit 2; }
MAJOR="${BRANCH%%.*}"
AUTOGEN_RANGE="[$MAJOR.0.0,$((MAJOR + 1)).0.0)"

LICENSES=(lgpl gpl)
PLATFORMS=(win64 winarm64 linux64 linuxarm64)

rid_of() {
  case "$1" in
    win64) echo win-x64 ;;
    winarm64) echo win-arm64 ;;
    linux64) echo linux-x64 ;;
    linuxarm64) echo linux-arm64 ;;
    *) echo "unknown platform $1" >&2; return 1 ;;
  esac
}
arch_of() { case "$1" in *arm64) echo arm64 ;; *) echo x64 ;; esac; }
label_of() {
  case "$1" in
    win64) echo "Windows x64" ;;
    winarm64) echo "Windows ARM64" ;;
    linux64) echo "Linux x64" ;;
    linuxarm64) echo "Linux ARM64" ;;
  esac
}
# Human-readable license name from the archive's LICENSE.txt, e.g. "GNU LESSER GENERAL PUBLIC LICENSE Version 3".
license_name_of() {
  local f="$WORK/licenses/$1.txt"
  echo "$(grep -m1 -E 'GNU (LESSER |AFFERO )?GENERAL PUBLIC LICENSE' "$f" | sed 's/^ *//;s/ *$//') $(grep -m1 -oE 'Version [0-9.]+' "$f")"
}
asset_of() {
  local ext=tar.xz
  [[ "$2" == win* ]] && ext=zip
  echo "ffmpeg-n$BRANCH-latest-$2-$1-shared-$BRANCH.$ext"
}

# "n9.1-10-g918444b930-20261204" -> 9.1.0.10, "n8.1.4-3-gdda796fddf-20261204" -> 8.1.4.3,
# "n9.1-20261204" (built exactly on the tag) -> 9.1.0
nuget_version_of() {
  local v="$1"
  if [[ "$v" =~ ^n([0-9]+)\.([0-9]+)(\.([0-9]+))?(-([0-9]+)-g[0-9a-f]+)? ]]; then
    local ver="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.${BASH_REMATCH[4]:-0}"
    local commits="${BASH_REMATCH[6]:-0}"
    [[ "$commits" != "0" ]] && ver="$ver.$commits"
    echo "$ver"
  else
    echo "Cannot parse FFmpeg version '$v'" >&2
    return 1
  fi
}

xml_escape() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

mkdir -p "$OUT" "$WORK"
echo "Work dir: $WORK"

curl -fsSL --retry 3 "$BASE_URL/checksums.sha256" -o "$WORK/checksums.sha256"

FFMPEG_VERSION=""
VERSION=""

# --- 1. Download, verify and stage every platform package -------------------
for lic in "${LICENSES[@]}"; do
  for plat in "${PLATFORMS[@]}"; do
    asset="$(asset_of "$lic" "$plat")"
    rid="$(rid_of "$plat")"
    id="FFmpegDotNet.bin.$lic.$plat"
    dl="$WORK/download/$lic-$plat"
    ex="$WORK/extract/$lic-$plat"
    stage="$WORK/stage/$id"
    rm -rf "$dl" "$ex" "$stage"
    mkdir -p "$dl" "$ex" "$stage/ffmpeg/$rid" "$stage/buildTransitive"

    echo "::group::$id <- $asset"
    curl -fSL --retry 3 --progress-bar "$BASE_URL/$asset" -o "$dl/$asset"
    expected="$(awk -v f="$asset" '$2 == f { print $1 }' "$WORK/checksums.sha256")"
    [[ -n "$expected" ]] || { echo "No checksum for $asset" >&2; exit 1; }
    echo "$expected  $dl/$asset" | sha256sum -c -

    if [[ "$asset" == *.zip ]]; then
      unzip -q "$dl/$asset" -d "$ex"
    else
      tar -xJf "$dl/$asset" -C "$ex"
    fi
    rm -f "$dl/$asset"
    top="$ex/${asset%.zip}"; top="${top%.tar.xz}"
    [[ -d "$top" ]] || { echo "Unexpected archive layout in $asset" >&2; exit 1; }

    # Version check: all archives of one branch must come from the same FFmpeg commit.
    fv="$(sed -n 's/^#define FFMPEG_VERSION "\(.*\)"$/\1/p' "$top/include/libavutil/ffversion.h")"
    if [[ -z "$FFMPEG_VERSION" ]]; then
      FFMPEG_VERSION="$fv"
      VERSION="$(nuget_version_of "$fv")"
      echo "FFmpeg $FFMPEG_VERSION -> NuGet version $VERSION"
    elif [[ "${fv%-*}" != "${FFMPEG_VERSION%-*}" ]]; then
      echo "Version mismatch: $asset is $fv, expected $FFMPEG_VERSION" >&2
      exit 1
    fi

    dest="$stage/ffmpeg/$rid"
    if [[ "$plat" == win* ]]; then
      cp "$top"/bin/*.dll "$top"/bin/*.exe "$dest/"
    else
      # Only the SONAME files (libavcodec.so.63 ...), dereferenced: nupkg (zip) cannot hold symlinks.
      find "$top/lib" -maxdepth 1 -regextype posix-extended -regex '.*/lib[a-z0-9_]+\.so\.[0-9]+' \
        -exec cp -L {} "$dest/" \;
      cp "$top"/bin/ffmpeg "$top"/bin/ffprobe "$top"/bin/ffplay "$dest/"
      # BtbN uses RPATH $ORIGIN/../lib; in the package everything lives in one folder.
      for f in "$dest"/*; do patchelf --set-rpath '$ORIGIN' "$f"; done
      chmod 0755 "$dest"/*
    fi
    # The license text shipped in the BtbN archive is the package license (LGPL or GPL, as built).
    cp "$top/LICENSE.txt" "$dest/LICENSE.txt"
    cp "$top/LICENSE.txt" "$stage/LICENSE.txt"
    mkdir -p "$WORK/licenses"
    cp "$top/LICENSE.txt" "$WORK/licenses/$lic.txt"
    rm -rf "$ex"
    echo "Staged: $(ls "$dest" | tr '\n' ' ')"
    echo "::endgroup::"
  done
done

DATE="$(date -u +%Y-%m-%d)"

write_readme() { # id summary assets license_name -> $stage/README.md
  sed -e "s|@PACKAGE_ID@|$1|g" -e "s|@SUMMARY@|$2|g" -e "s|@FFMPEG_VERSION@|$FFMPEG_VERSION|g" \
      -e "s|@BRANCH@|$BRANCH|g" -e "s|@ASSETS@|$3|g" -e "s|@LICENSE_NAME@|$4|g" \
      "$TEMPLATES/README.package.md" > "$5/README.md"
}

pack() { # stage dir
  local stage="$1"
  cp "$TEMPLATES/Pack.csproj" "$stage/Pack.csproj"
  dotnet pack "$stage/Pack.csproj" -nologo -v:q -o "$OUT" \
    -p:NuspecFile="$stage/package.nuspec" -p:NuspecBasePath="$stage"
}

common_metadata() { # id title description
  cat <<EOF
    <id>$1</id>
    <version>$VERSION</version>
    <title>$2</title>
    <authors>$AUTHORS</authors>
    <owners>$AUTHORS</owners>
    <requireLicenseAcceptance>false</requireLicenseAcceptance>
    <license type="file">LICENSE.txt</license>
    <projectUrl>$REPO_URL</projectUrl>
    <repository type="git" url="$REPO_URL.git" />
    <readme>README.md</readme>
    <tags>ffmpeg ffmpegdotnet native binaries video audio</tags>
    <description>$(printf '%s' "$3" | xml_escape)</description>
    <releaseNotes>FFmpeg $FFMPEG_VERSION (release branch $BRANCH), BtbN/FFmpeg-Builds autobuild packed on $DATE: https://github.com/BtbN/FFmpeg-Builds/releases</releaseNotes>
EOF
}

# --- 2. Platform packages ---------------------------------------------------
for lic in "${LICENSES[@]}"; do
  for plat in "${PLATFORMS[@]}"; do
    rid="$(rid_of "$plat")"; arch="$(arch_of "$plat")"; label="$(label_of "$plat")"
    id="FFmpegDotNet.bin.$lic.$plat"
    stage="$WORK/stage/$id"
    LIC_UP="$(echo "$lic" | tr a-z A-Z)"
    desc="$LIC_UP FFmpeg $FFMPEG_VERSION shared libraries and executables for $label, for use with FFmpegDotNet. The files are copied to ./ffmpeg/$rid/ in the build output."

    extra=""
    if [[ "$plat" == linux* ]]; then
      # NuGet does not preserve the executable bit; restore it after copying on non-Windows hosts.
      safe="$(echo "$id" | tr '.' '_')"
      extra="  <Target Name=\"_${safe}_SetExecutable\" AfterTargets=\"CopyFilesToOutputDirectory\" Condition=\"!\$([MSBuild]::IsOSPlatform('Windows')) And Exists('\$(OutDir)ffmpeg/$rid/ffmpeg')\">
    <Exec Command=\"chmod +x &quot;\$(OutDir)ffmpeg/$rid/ffmpeg&quot; &quot;\$(OutDir)ffmpeg/$rid/ffprobe&quot; &quot;\$(OutDir)ffmpeg/$rid/ffplay&quot;\" ContinueOnError=\"true\" StandardOutputImportance=\"low\" />
  </Target>"
    fi
    sed -e "s|@PACKAGE_ID@|$id|g" -e "s|@RID@|$rid|g" -e "s|@ARCH@|$arch|g" \
      "$TEMPLATES/platform.props" > "$stage/buildTransitive/$id.props.tmp"
    awk -v extra="$extra" '{ if ($0 == "@EXTRA@") { if (extra != "") print extra } else print }' \
      "$stage/buildTransitive/$id.props.tmp" > "$stage/buildTransitive/$id.props"
    rm "$stage/buildTransitive/$id.props.tmp"

    write_readme "$id" "$LIC_UP FFmpeg shared build for **$label**." "$(asset_of "$lic" "$plat")" "$(license_name_of "$lic")" "$stage"

    cat > "$stage/package.nuspec" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
$(common_metadata "$id" "FFmpeg $LIC_UP binaries for $label" "$desc")
    <dependencies>
      <dependency id="FFmpegDotNet._AutoGen" version="$AUTOGEN_RANGE" />
    </dependencies>
  </metadata>
  <files>
    <file src="ffmpeg/$rid/**" target="ffmpeg/$rid" />
    <file src="buildTransitive/$id.props" target="buildTransitive/" />
    <file src="buildTransitive/$id.props" target="build/" />
    <file src="README.md" target="" />
    <file src="LICENSE.txt" target="" />
  </files>
</package>
EOF
    echo "Packing $id $VERSION"
    pack "$stage"
  done
done

# --- 3. Meta packages -------------------------------------------------------
meta_stage() { # id summary license deps...
  local id="$1" summary="$2" lic="$3"; shift 3
  local stage="$WORK/stage/$id"
  rm -rf "$stage"; mkdir -p "$stage"
  cp "$WORK/licenses/$lic.txt" "$stage/LICENSE.txt"
  local deps=""
  for d in "$@"; do deps+="      <dependency id=\"$d\" version=\"[$VERSION]\" />"$'\n'; done
  write_readme "$id" "$summary" "ffmpeg-n$BRANCH-latest-{platform}-$lic-shared-$BRANCH" "$(license_name_of "$lic")" "$stage"
  cat > "$stage/package.nuspec" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
  <metadata>
$(common_metadata "$id" "$META_TITLE" "$META_DESC")
    <dependencies>
$deps    </dependencies>
  </metadata>
  <files>
    <file src="README.md" target="" />
    <file src="LICENSE.txt" target="" />
  </files>
</package>
EOF
  echo "Packing $id $VERSION"
  pack "$stage"
}

for lic in "${LICENSES[@]}"; do
  LIC_UP="$(echo "$lic" | tr a-z A-Z)"
  deps=()
  for plat in "${PLATFORMS[@]}"; do deps+=("FFmpegDotNet.bin.$lic.$plat"); done
  META_TITLE="FFmpeg $LIC_UP binaries (all platforms)"
  META_DESC="$LIC_UP FFmpeg $FFMPEG_VERSION binaries for Windows x64/ARM64 and Linux x64/ARM64, for use with FFmpegDotNet. References all FFmpegDotNet.bin.$lic.* platform packages; files are copied to ./ffmpeg/{os}-{arch}/."
  meta_stage "FFmpegDotNet.bin.$lic" "Meta package referencing every $LIC_UP platform package." "$lic" "${deps[@]}"
done

if [[ "$LEGACY" == "--legacy" ]]; then
  META_TITLE="[Deprecated] FFmpeg binaries for Windows (x64)"
  META_DESC="DEPRECATED: use FFmpegDotNet.bin.lgpl.win64 (Windows x64 only) or FFmpegDotNet.bin.lgpl / FFmpegDotNet.bin.gpl (all platforms) instead. This package now only references FFmpegDotNet.bin.lgpl.win64 so existing projects keep working; the files are still copied to ./ffmpeg/win-x64/."
  meta_stage "FFmpegDotNet.bin.winx64" "**Deprecated.** Use \`FFmpegDotNet.bin.lgpl.win64\`, \`FFmpegDotNet.bin.lgpl\` or \`FFmpegDotNet.bin.gpl\` instead. This version only references \`FFmpegDotNet.bin.lgpl.win64\`." "lgpl" "FFmpegDotNet.bin.lgpl.win64"
fi

echo "VERSION=$VERSION" > "$OUT/version.env"
echo "FFMPEG_VERSION=$FFMPEG_VERSION" >> "$OUT/version.env"
ls -la "$OUT"
