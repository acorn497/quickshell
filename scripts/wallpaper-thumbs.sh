#!/usr/bin/env bash
# Reads absolute image paths on stdin, one per line, and prints "path<TAB>thumbnail"
# for every readable image. Missing thumbnails are generated (up to 4 at a time).
# The cache key includes the mtime, so an edited wallpaper gets a fresh thumbnail.

thumb_dir="${WALLPAPER_THUMB_DIR:-$HOME/.cache/quickshell/wallpaper-thumbs}"
mkdir -p "$thumb_dir" || exit 1

# One printf per line keeps parallel workers from interleaving their output.
emit() {
    printf '%s\t%s\n' "$1" "$2"
}

process() {
    local src="$1"
    [ -n "$src" ] && [ -r "$src" ] || return 0

    local mtime key cache tmp
    mtime=$(stat -c '%.9Y' "$src" 2>/dev/null) || return 0
    key=$(printf '%s\t%s' "$src" "$mtime" | sha1sum | cut -d' ' -f1)
    cache="$thumb_dir/$key.jpg"

    if [ -s "$cache" ]; then
        emit "$src" "$cache"
        return 0
    fi

    tmp="$thumb_dir/.$key.$$.tmp.jpg"
    if magick "$src[0]" -resize 480x270^ -gravity center -extent 480x270 -quality 82 "$tmp" 2>/dev/null \
        && mv -f "$tmp" "$cache"; then
        emit "$src" "$cache"
    else
        rm -f "$tmp"
    fi
    return 0
}

export thumb_dir
export -f emit process

xargs -r -d '\n' -P 4 -n 1 bash -c 'process "$1"' _
exit 0
