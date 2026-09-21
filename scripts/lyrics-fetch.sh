#!/usr/bin/env bash
set -u

# Looks up synced (or plain) lyrics for one track via lrclib.net - free, no
# API key. Args: artist title album duration_seconds (album/duration may be
# empty). Output protocol (first line is a tag, rest is the payload):
#   SYNCED\n<LRC text>      - line-timestamped lyrics
#   PLAIN\n<plain text>     - lyrics with no timestamps
#   NOT_FOUND               - lrclib has nothing for this track
#   ERROR\t<reason>         - missing deps / bad args / network failure
#
# Cached forever under XDG_CACHE_HOME - lyrics for a given artist/title/album
# don't change, unlike local-weather.sh's TTL'd cache.

fail() {
  printf 'ERROR\t%s\n' "$1"
  exit 0
}

need() {
  command -v "$1" >/dev/null 2>&1 || fail "Missing $1"
}

need curl
need jq

artist="${1:-}"
title="${2:-}"
album="${3:-}"
duration="${4:-}"

[ -n "$artist" ] && [ -n "$title" ] || fail "Missing artist/title"

urlenc() {
  jq -rn --arg v "$1" '$v|@uri'
}

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
mkdir -p "$CACHE_DIR" 2>/dev/null || true
cache_key=$(printf '%s\x1f%s\x1f%s' "$artist" "$title" "$album" | sha1sum | awk '{print $1}')
cache_file="$CACHE_DIR/lyrics-$cache_key.txt"

if [ -s "$cache_file" ]; then
  cat "$cache_file"
  exit 0
fi

fetch() {
  curl -fsS --max-time 6 --retry 1 -A "quickshell-lyrics/1.0" "$1" 2>/dev/null
}

get_url="https://lrclib.net/api/get?artist_name=$(urlenc "$artist")&track_name=$(urlenc "$title")"
[ -n "$album" ] && get_url="${get_url}&album_name=$(urlenc "$album")"
[ -n "$duration" ] && get_url="${get_url}&duration=${duration}"

response=$(fetch "$get_url")

# /api/get requires a near-exact match and 404s otherwise; /api/search is
# fuzzier and returns an array - fall back to its first hit.
if [ -z "$response" ]; then
  search_url="https://lrclib.net/api/search?artist_name=$(urlenc "$artist")&track_name=$(urlenc "$title")"
  response=$(fetch "$search_url" | jq -c '.[0] // empty' 2>/dev/null)
fi

if [ -z "$response" ] || [ "$response" = "null" ]; then
  printf 'NOT_FOUND\n' | tee "$cache_file"
  exit 0
fi

synced=$(printf '%s' "$response" | jq -r '.syncedLyrics // empty')
plain=$(printf '%s' "$response" | jq -r '.plainLyrics // empty')

if [ -n "$synced" ] && [ "$synced" != "null" ]; then
  { printf 'SYNCED\n'; printf '%s\n' "$synced"; } | tee "$cache_file" >/dev/null
  cat "$cache_file"
elif [ -n "$plain" ] && [ "$plain" != "null" ]; then
  { printf 'PLAIN\n'; printf '%s\n' "$plain"; } | tee "$cache_file" >/dev/null
  cat "$cache_file"
else
  printf 'NOT_FOUND\n' | tee "$cache_file"
fi
