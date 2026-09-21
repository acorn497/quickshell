#!/usr/bin/env bash
set -euo pipefail

mode="tonal"
base_color="#1F2A24"
image_path=""
# Minimum contrast the accent must reach against the panel it is drawn on.
# 4.5 is the WCAG figure for text and the accent is used for labels and icons,
# not just fills. Lower it if pale wallpapers are coming out washed out: the
# lift preserves hue but a low-chroma source has to go very light to reach a
# high ratio, and there is nothing else for it to trade.
accent_contrast="4.5"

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

# Same average again but in linear light, which is what alpha compositing and
# WCAG contrast actually operate on. The gamma-encoded figure above stays as
# the light/dark decision because its 100 threshold is tuned to that scale.
wallpaper_y="$(
  magick "${image_path}[0]" \
    -auto-orient \
    -colorspace RGB \
    -resize 1x1! \
    -format '%[fx:0.2126*r+0.7152*g+0.0722*b]' \
    info:
)"

palette="$(
  printf '%s\n' "$histogram" \
    | awk -v mode="$mode" -v base="$base_color" -v wallpaperLum="$wallpaper_luma" -v wallpaperY="$wallpaper_y" -v accentContrast="$accent_contrast" '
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

      # ---- tone space -------------------------------------------------------
      # The luma() above is computed on gamma-encoded sRGB, so it is not
      # perceived lightness and cannot be reasoned about for contrast. These
      # work in CIE L* ("tone") and relative luminance instead.
      function lin(c) { c = c / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ^ 2.4 }
      function gam(c) {
        if (c < 0) c = 0
        if (c > 1) c = 1
        return (c <= 0.0031308 ? c * 12.92 : 1.055 * (c ^ (1 / 2.4)) - 0.055) * 255
      }
      function relY(r, gg, b) { return 0.2126 * lin(r) + 0.7152 * lin(gg) + 0.0722 * lin(b) }
      function yOfHex(h) {
        unpack(substr(h, 2, 6), "y")
        return relY(g["yr"], g["yg"], g["yb"])
      }
      function toneFromY(y) { return y <= 0.008856 ? y * 903.2963 : 116 * (y ^ (1 / 3)) - 16 }
      function yAtTone(t) { return t <= 8 ? t / 903.2963 : ((t + 16) / 116) ^ 3 }
      function ratioOf(y1, y2) { return y1 > y2 ? (y1 + 0.05) / (y2 + 0.05) : (y2 + 0.05) / (y1 + 0.05) }
      # Re-tone to an exact L* while holding the hue. The scaling happens in
      # linear light because that is what preserves hue - the old lightening
      # path blended toward white on gamma values, which desaturates and drags
      # the hue as it brightens. When a channel would clip, desaturate toward
      # white instead of letting the clip skew the colour.
      function atTone(h, t,    target, y, lr, lg, lb, peak, yb, w, v) {
        unpack(substr(h, 2, 6), "q")
        if (t < 0) t = 0
        if (t > 100) t = 100
        target = yAtTone(t)
        y = relY(g["qr"], g["qg"], g["qb"])
        if (y <= 0) { v = gam(target); return color(v, v, v) }
        lr = lin(g["qr"]) * (target / y)
        lg = lin(g["qg"]) * (target / y)
        lb = lin(g["qb"]) * (target / y)
        peak = lr > lg ? lr : lg
        peak = peak > lb ? peak : lb
        if (peak > 1) {
          lr = lr / peak; lg = lg / peak; lb = lb / peak
          yb = 0.2126 * lr + 0.7152 * lg + 0.0722 * lb
          w = yb >= 1 ? 0 : (target - yb) / (1 - yb)
          if (w < 0) w = 0
          if (w > 1) w = 1
          lr = lr + (1 - lr) * w; lg = lg + (1 - lg) * w; lb = lb + (1 - lb) * w
        }
        return color(gam(lr), gam(lg), gam(lb))
      }
      # Push a colour to at least `ratio` against the background it is drawn on.
      # Brightening is tried first; if even tone 100 cannot reach the ratio (a
      # pale wallpaper), it goes the other way and darkens instead.
      # Brightening and darkening are two different equations for the same
      # ratio, so both are tried and the better one wins - picking by which
      # raw target overflowed 1 (the old approach) meant a background that
      # merely fell a hair short of reaching `ratio` by brightening (e.g.
      # 4.31 vs a 4.5 target) got shoved all the way to the darken branch,
      # crushing the accent to near-black to nominally hit the number. A
      # floor (minTargetY) also caps how far darkening is allowed to go, so a
      # background that is simply too bright for `ratio` to be reachable at
      # all comes out as a usable dim color instead of literal black - a
      # slightly-under-target accent reads fine, a black one reads as no
      # accent at all.
      function ensureContrast(h, bgY, ratio,    y, brightNeed, darkNeed, brightRatio, darkRatio, minTargetY) {
        y = yOfHex(h)
        if (ratioOf(y, bgY) >= ratio) return h

        minTargetY = yAtTone(14)

        brightNeed = (bgY + 0.05) * ratio - 0.05
        if (brightNeed > 1) brightNeed = 1
        if (brightNeed < 0) brightNeed = 0
        brightRatio = ratioOf(brightNeed, bgY)

        darkNeed = (bgY + 0.05) / ratio - 0.05
        if (darkNeed < minTargetY) darkNeed = minTargetY
        if (darkNeed > 1) darkNeed = 1
        darkRatio = ratioOf(darkNeed, bgY)

        if (brightRatio >= ratio && darkRatio >= ratio)
          return (abs(brightNeed - y) <= abs(darkNeed - y)) ? atTone(h, toneFromY(brightNeed)) : atTone(h, toneFromY(darkNeed))
        if (brightRatio >= ratio)
          return atTone(h, toneFromY(brightNeed))
        if (darkRatio >= ratio)
          return atTone(h, toneFromY(darkNeed))
        return (brightRatio >= darkRatio) ? atTone(h, toneFromY(brightNeed)) : atTone(h, toneFromY(darkNeed))
      }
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

        # The surface has to exist before the accents can be checked against
        # it, so it is built here rather than after them as it used to be -
        # nothing below reads the pre-contrast primary.
        neutral = adjust(neutral, 84, 190, mode == "monochrome" ? 0 : 8)
        if (tone == "light")
          surface = adjust(mix(neutral, base, 0.72), 46, 96, 0)
        else
          surface = adjust(mix(neutral, base, 0.62), 54, 116, 0)

        # What the accent is actually drawn on: AppTheme.qml lays the surface
        # over the blurred wallpaper at 0.58 (dark) / 0.78 (light) alpha, so
        # neither the surface nor the wallpaper alone is the real background.
        # Composited in linear light, which is where alpha actually works.
        panelAlpha = tone == "light" ? 0.78 : 0.58
        wallY = wallpaperY + 0
        if (wallY < 0) wallY = 0
        if (wallY > 1) wallY = 1
        bgY = yOfHex(surface) * panelAlpha + wallY * (1 - panelAlpha)

        # The old adjust() only clamped into an absolute luma window and never
        # looked at what the colour would sit on, so a muted wallpaper plus a
        # dark base could land the accent a few points off its own panel. 4.5
        # is the WCAG figure for text, and the accent is used for labels and
        # icons, not just fills.
        target = accentContrast + 0
        if (target < 1) target = 4.5
        # Captured before ensureContrast can push primary hard toward black/
        # white chasing 4.5:1 - that boost is only needed because primary also
        # has to work as legible text/icon/border. tint exists for the
        # opposite job (a soft translucent fill/wash), so it is built from the
        # pre-boost colour and given no contrast floor of its own: a fill
        # does not need to read as text, and forcing one to the same ratio is
        # exactly what was making low-alpha cards/toggles/buttons look like
        # solid saturated paint instead of a tint.
        tintBase = primary
        tint = mix(tintBase, neutral, 0.55)
        primary = ensureContrast(primary, bgY, target)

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

        # 3.0 rather than 4.5: these carry secondary emphasis and large shapes,
        # where the WCAG non-text threshold applies.
        supportTarget = target * 0.667
        if (supportTarget < 1.5) supportTarget = 1.5
        secondary = ensureContrast(secondary, bgY, supportTarget)
        tertiary = ensureContrast(tertiary, bgY, supportTarget)

        accentAlt = adjust(mix(primary, "#FFFFFF", 0.20), 98, 224, mode == "monochrome" ? 0 : 26)
        accentAlt = ensureContrast(accentAlt, bgY, target)

        print "accent\t" primary
        print "accentAlt\t" accentAlt
        print "tint\t" tint
        print "primary\t" primary
        print "secondary\t" secondary
        print "tertiary\t" tertiary
        print "neutral\t" neutral
        print "surface\t" surface
        print "tone\t" tone
        print "luma\t" int(wallpaperLum + 0.5)
        print "contrast\t" sprintf("%.2f", ratioOf(yOfHex(primary), bgY))
      }
    '
)"

printf '%s\n' "$palette"
printf 'mode\t%s\n' "$mode"
printf 'base\t%s\n' "$base_color"
printf 'source\t%s\n' "$image_path"
tone="$(printf '%s\n' "$palette" | awk -F '\t' '$1 == "tone" { print $2; exit }')"
contrast="$(printf '%s\n' "$palette" | awk -F '\t' '$1 == "contrast" { print $2; exit }')"
printf 'status\tSampled %s · %s · %s · %s:1\n' "$(basename "$image_path")" "$mode" "${tone:-dark}" "${contrast:-?}"
