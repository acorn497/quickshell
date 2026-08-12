#!/usr/bin/env bash
set -euo pipefail

mode="tonal"
base_color="#1F2A24"
image_path=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)
      mode="${2:-tonal}"
      shift 2
      ;;
    --base)
      base_color="${2:-#1F2A24}"
      shift 2
      ;;
    --preview)
      shift
      ;;
    *)
      image_path="$1"
      shift
      ;;
  esac
done

case "$mode" in
  tonal|content|expressive|fidelity|fruit|monochrome|neutral|rainbow) ;;
  *) mode="tonal" ;;
esac

if [[ ! "$base_color" =~ ^#[0-9A-Fa-f]{6}$ ]]; then
  base_color="#1F2A24"
fi
base_color="${base_color^^}"

is_image_file() {
  [ -f "$1" ] || return 1
  case "${1,,}" in
    *.jpg|*.jpeg|*.png|*.webp|*.gif) return 0 ;;
    *) return 1 ;;
  esac
}

find_awww_image() {
  if command -v awww >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    awww query -j 2>/dev/null \
      | jq -r '.. | strings? // empty' 2>/dev/null \
      | while IFS= read -r candidate; do
          if is_image_file "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
          fi
        done
  fi
}

if ! is_image_file "$image_path"; then
  image_path="$(find_awww_image 2>/dev/null | head -n 1 || true)"
fi

if ! is_image_file "$image_path"; then
  printf 'error\tNo wallpaper image found\n'
  exit 1
fi

histogram="$(
  magick "${image_path}[0]" \
    -auto-orient \
    -resize 96x96^ \
    -gravity center \
    -extent 96x96 \
    -colorspace sRGB \
    -colors 16 \
    -depth 8 \
    -format %c histogram:info:-
)"

wallpaper_luma="$(
  magick "${image_path}[0]" \
    -auto-orient \
    -resize 1x1! \
    -colorspace sRGB \
    -format '%[fx:(0.2126*r+0.7152*g+0.0722*b)*255]' \
    info:
)"

palette="$(
  printf '%s\n' "$histogram" \
    | awk -v mode="$mode" -v base="$base_color" -v wallpaperLum="$wallpaper_luma" '
      function abs(v) { return v < 0 ? -v : v }
      function clamp(v) { return v < 0 ? 0 : v > 255 ? 255 : int(v + 0.5) }
      function hex(v) { return sprintf("%02X", clamp(v)) }
      function color(r, g, b) { return "#" hex(r) hex(g) hex(b) }
      function hex2dec(h, i, n, c, value) {
        value = 0
        for (i = 1; i <= length(h); i++) {
          c = substr(h, i, 1)
          n = index("0123456789ABCDEF", toupper(c)) - 1
          value = value * 16 + n
        }
        return value
      }
      function unpack(h, prefix) {
        g[prefix "r"] = hex2dec(substr(h, 1, 2))
        g[prefix "g"] = hex2dec(substr(h, 3, 2))
        g[prefix "b"] = hex2dec(substr(h, 5, 2))
      }
      function mix(h1, h2, amount,    r, gg, b) {
        unpack(substr(h1, 2, 6), "a")
        unpack(substr(h2, 2, 6), "m")
        r = g["ar"] * (1 - amount) + g["mr"] * amount
        gg = g["ag"] * (1 - amount) + g["mg"] * amount
        b = g["ab"] * (1 - amount) + g["mb"] * amount
        return color(r, gg, b)
      }
      function rotate(h,    r, gg, b) {
        unpack(substr(h, 2, 6), "x")
        r = g["xb"]
        gg = g["xr"]
        b = g["xg"]
        return adjust(color(r, gg, b), 72, 210, 42)
      }
      function luma(r, gg, b) { return 0.2126 * r + 0.7152 * gg + 0.0722 * b }
      function adjust(h, minLum, maxLum, minSat,    r, gg, b, max, min, lum, sat, target, factor, avg) {
        unpack(substr(h, 2, 6), "j")
        r = g["jr"]; gg = g["jg"]; b = g["jb"]
        max = r > gg ? r : gg; max = max > b ? max : b
        min = r < gg ? r : gg; min = min < b ? min : b
        sat = max - min
        lum = luma(r, gg, b)
        if (lum < minLum) {
          target = minLum
          factor = (target - lum) / 255
          r += (255 - r) * factor
          gg += (255 - gg) * factor
          b += (255 - b) * factor
        } else if (lum > maxLum) {
          factor = maxLum / lum
          r *= factor
          gg *= factor
          b *= factor
        }
        max = r > gg ? r : gg; max = max > b ? max : b
        min = r < gg ? r : gg; min = min < b ? min : b
        sat = max - min
        if (sat < minSat) {
          avg = (r + gg + b) / 3
          factor = minSat / (sat + 1)
          r = avg + (r - avg) * factor
          gg = avg + (gg - avg) * factor
          b = avg + (b - avg) * factor
        }
        return color(r, gg, b)
      }
      function consider(slot, score, h) {
        if (score > bestScore[slot]) {
          bestScore[slot] = score
          bestHex[slot] = h
        }
      }
      match($0, /^[[:space:]]*([0-9]+):/, countParts) && match($0, /#[0-9A-Fa-f]{6,8}/) {
        count = countParts[1] + 0
        h = substr($0, RSTART + 1, 6)
        r = hex2dec(substr(h, 1, 2))
        gg = hex2dec(substr(h, 3, 2))
        b = hex2dec(substr(h, 5, 2))
        max = r > gg ? r : gg; max = max > b ? max : b
        min = r < gg ? r : gg; min = min < b ? min : b
        sat = max - min
        lum = luma(r, gg, b)
        balance = 1 - abs(lum - 145) / 190
        if (balance < 0.18) balance = 0.18
        h = "#" h
        if (lum >= 38 && lum <= 236) {
          consider("dominant", count * (sat + 20) * balance, h)
          consider("vivid", count * (sat + 62) * balance, h)
          consider("content", count * (sat + 36) * (lum > 54 ? 1 : 0.35), h)
          consider("neutral", count * (260 - sat) * (lum > 62 && lum < 220 ? 1 : 0.25), h)
          if (sat >= 16)
            consider("chromatic", count * (sat + 18) * balance, h)
        }
      }
      END {
        wallpaperLum = wallpaperLum >= 0 ? wallpaperLum : 128
        tone = wallpaperLum >= 100 ? "light" : "dark"
        dominant = bestHex["dominant"] != "" ? bestHex["dominant"] : "#8FEA63"
        chromatic = bestHex["chromatic"] != "" ? bestHex["chromatic"] : dominant
        vivid = bestHex["vivid"] != "" ? bestHex["vivid"] : chromatic
        content = bestHex["content"] != "" ? bestHex["content"] : chromatic
        neutral = bestHex["neutral"] != "" ? bestHex["neutral"] : "#6D746B"

        if (mode == "content" || mode == "fidelity")
          primary = adjust(content, 74, 204, mode == "fidelity" ? 26 : 38)
        else if (mode == "expressive")
          primary = adjust(vivid, 84, 214, 62)
        else if (mode == "fruit")
          primary = adjust(mix(vivid, "#FFD166", 0.22), 82, 214, 58)
        else if (mode == "monochrome")
          primary = adjust(neutral, 94, 196, 0)
        else if (mode == "neutral")
          primary = adjust(mix(chromatic, neutral, 0.62), 86, 198, 18)
        else if (mode == "rainbow")
          primary = adjust(vivid, 86, 218, 70)
        else
          primary = adjust(chromatic, 82, 208, 34)

        if (mode == "monochrome") {
          secondary = adjust(mix(neutral, "#FFFFFF", 0.16), 96, 204, 0)
          tertiary = adjust(mix(neutral, "#000000", 0.18), 72, 184, 0)
        } else if (mode == "rainbow") {
          secondary = rotate(primary)
          tertiary = rotate(secondary)
        } else if (mode == "expressive") {
          secondary = rotate(mix(primary, vivid, 0.34))
          tertiary = adjust(mix(primary, "#F26D6D", 0.32), 82, 214, 48)
        } else if (mode == "fruit") {
          secondary = adjust(mix(primary, "#78E6B0", 0.36), 82, 212, 46)
          tertiary = adjust(mix(primary, "#F26D6D", 0.26), 82, 212, 48)
        } else {
          secondary = adjust(mix(primary, neutral, 0.38), 82, 206, 24)
          tertiary = adjust(mix(rotate(primary), neutral, 0.22), 82, 210, 34)
        }

        neutral = adjust(neutral, 84, 190, mode == "monochrome" ? 0 : 8)
        if (tone == "light")
          surface = adjust(mix(neutral, base, 0.72), 46, 96, 0)
        else
          surface = adjust(mix(neutral, base, 0.62), 54, 116, 0)
        accentAlt = adjust(mix(primary, "#FFFFFF", 0.20), 98, 224, mode == "monochrome" ? 0 : 26)

        print "accent\t" primary
        print "accentAlt\t" accentAlt
        print "primary\t" primary
        print "secondary\t" secondary
        print "tertiary\t" tertiary
        print "neutral\t" neutral
        print "surface\t" surface
        print "tone\t" tone
        print "luma\t" int(wallpaperLum + 0.5)
      }
    '
)"

printf '%s\n' "$palette"
printf 'mode\t%s\n' "$mode"
printf 'base\t%s\n' "$base_color"
printf 'source\t%s\n' "$image_path"
tone="$(printf '%s\n' "$palette" | awk -F '\t' '$1 == "tone" { print $2; exit }')"
printf 'status\tSampled %s · %s · %s\n' "$(basename "$image_path")" "$mode" "${tone:-dark}"
