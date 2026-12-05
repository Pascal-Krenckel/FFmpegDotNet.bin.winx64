# Shared helper, sourced by build/pack.sh and the workflow.
# FFmpeg version string (from ffversion.h) -> NuGet package version.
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
