#!/usr/bin/env bash
set -euo pipefail
mode=tonal
base_color='#1F2A24'
base_mode=manual
image_path=''
scheme=dark
region='0.30,0.00,0.40,0.45'
# liquid = translucent panels over the blurred wallpaper; classic = opaque panels.
style=liquid
# Minimum contrast the accent must reach against the composited panel.
accent_contrast=4.5
while (($#)); do
  case "$1" in
    --mode)
      mode="${2:-tonal}"
      shift 2
      ;;
    --base)
      base_color="${2:-#1F2A24}"
      shift 2
      ;;
    --scheme)
      scheme="${2:-dark}"
      shift 2
      ;;
    --style)
      style="${2:-liquid}"
      shift 2
      ;;
    --region)
      region="${2:-0.30,0.00,0.40,0.45}"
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
  *) mode=tonal ;;
esac
case "$style" in
  liquid|classic) ;;
  *) style=liquid ;;
esac
case "${scheme,,}" in
  dark|dim|light) scheme="${scheme,,}" ;;
  *) scheme=dark ;;
esac
if [[ "${base_color,,}" == auto ]]; then base_mode=auto
elif [[ "$base_color" =~ ^#[0-9A-Fa-f]{6}$ ]]; then base_color="${base_color^^}"
else base_color='#1F2A24'; fi
is_image_file() { [[ -f "$1" ]] || return 1; case "${1,,}" in *.jpg|*.jpeg|*.png|*.webp|*.gif) return 0;; *) return 1;; esac; }
find_awww_image() { if command -v awww >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then awww query -j 2>/dev/null | jq -r '.. | strings? // empty' 2>/dev/null | while IFS= read -r candidate; do if is_image_file "$candidate"; then printf '%s\n' "$candidate"; return 0; fi; done; fi; }
if ! is_image_file "$image_path"; then image_path="$(find_awww_image 2>/dev/null | head -n 1 || true)"; fi
if ! is_image_file "$image_path"; then printf 'error\tNo wallpaper image found\n'; exit 1; fi
raw="$(mktemp)"; trap 'rm -f "$raw"' EXIT
magick -define jpeg:size=384x216 "${image_path}[0]" -auto-orient -resize '96x54^' -gravity center -extent 96x54 -depth 8 RGB:"$raw"
SAMPLER_CONTRAST="$accent_contrast" SAMPLER_MODE="$mode" SAMPLER_SCHEME="$scheme" SAMPLER_STYLE="$style" SAMPLER_BASE="$base_color" SAMPLER_BASE_MODE="$base_mode" SAMPLER_REGION="$region" SAMPLER_IMAGE="$image_path" SAMPLER_RAW="$raw" python3 -I - <<'PY'
import os
import math
import random

# Pixel grid matches a 16:9 crop while keeping the sampler fast.
BLUR_NOISE = 0.020  # Suppresses visible gradients from banding.
BLUR_DARK_BRIGHTNESS = 1.000  # Avoids dimming dark panels twice.
BLUR_DARK_CONTRAST = 0.900  # Softens high-contrast detail behind dark panels.
BLUR_DARK_VIBRANCY = 0.120  # Adds restrained colour to dark blurred panels.
BLUR_LIGHT_VIBRANCY = 0.080  # Keeps light panels visually quiet.
DIM_SURFACE_L = 0.40  # Mid-grey glass; lighter fails light-text contrast over bright wallpapers.
DIM_SURFACE_MAX_C = 0.030  # Restrains colour in the dim glass.
DIM_PANEL_ALPHA = 0.82  # Lower lets bright wallpapers wash out the light text (measured: 0.66 -> 29/42 pass).
BRIGHT_SURFACE_L = 0.54  # Brightest glass that still carries light text.
BRIGHT_SURFACE_MIN_L = 0.36  # Floor for bright wallpapers, where the text guard lowers the glass.
BRIGHT_SURFACE_MAX_C = 0.030  # Restrains colour in the bright glass.
BRIGHT_PANEL_ALPHA = 0.84  # Opaque enough that the wallpaper barely shows through the bright glass.
SURFACE_TRIM_MAX_DROP = 0.08  # Deepest the glass may step down in L so pure white can reach the contrast floor.
SURFACE_TRIM_MIN_L = 0.12  # The glass never gets darker than this, even when white still falls short.
SURFACE_TRIM_STEP = 0.01  # Lightness step for each trim of the glass.
BLUR_BRIGHT_BRIGHTNESS = 1.000  # Keeps the bright scheme at its sampled brightness.
BLUR_BRIGHT_CONTRAST = 0.900  # Softens high-contrast detail behind bright panels.
BLUR_BRIGHT_VIBRANCY = 0.160  # Adds restrained colour to bright blurred panels.
BRIGHT_TEXT_Y_HEX = '#F7FBF3'  # Light text colour the bright glass must keep readable (AppTheme dim textColor).
# Classic panels are opaque: nothing of the wallpaper shows through, so the surface no longer has to
# follow the wallpaper's tone and contrast is measured against the surface alone.
CLASSIC_DARK_L = (0.22, 0.30)  # A dark slab; the liquid range (0.21-0.45) assumes wallpaper behind it.
CLASSIC_DARK_MAX_C = 0.035  # More than this reads as a coloured slab rather than a tinted grey.
CLASSIC_LIGHT_L = 0.93  # Opaque light panels; the liquid 0.80 looks dirty without wallpaper behind it.
CLASSIC_LIGHT_MAX_C = 0.018
BLUR_LIGHT_BRIGHTNESS = 1.000  # Keeps the light scheme from lifting the wallpaper twice.
BLUR_LIGHT_CONTRAST = 0.880  # Softens detail behind the translucent panel.
BLUR_LIGHT_SCHEME_VIBRANCY = 0.140  # Keeps the light scheme from going grey.
BLUR_DIM_BRIGHTNESS = 1.000  # Keeps the dim scheme at its sampled brightness.
BLUR_DIM_CONTRAST = 0.900  # Softens high-contrast detail behind dim panels.
BLUR_DIM_VIBRANCY = 0.160  # Adds restrained colour to dim blurred panels.
SAT_SCALE = 960
RELATIVE_CHROMA_CAP = 0.88  # Gamut-edge colours look neon on a translucent panel.
# old.sh's minimum saturation was an RGB max-min; /680 reproduces how vivid
# its floors looked once lifted (rainbow 70 -> C 0.103).
MIN_CHROMA_SCALE = 680
CONTRAST_FLOOR = float(os.environ.get('SAMPLER_CONTRAST') or 4.5)  # accent_contrast in the bash header
CLUSTER_COUNT = 24
KMEANS_ITERATIONS = 10
SAMPLE_STRIDE = 4
REGION_DEFAULT = '0.30,0.00,0.40,0.45'
def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))

def lin(x):
    x = x / 255
    return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4

def gam(x):
    x = clamp(x)
    return 12.92 * x if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055

def rgb_lab(rgb):
    r, g, b = map(lin, rgb)
    l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
    l, m, s = (math.copysign(abs(l) ** (1 / 3), l), math.copysign(abs(m) ** (1 / 3), m), math.copysign(abs(s) ** (1 / 3), s))
    return (0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s)

def lab_rgb(v):
    L, a, b = v
    l = L + 0.3963377774 * a + 0.2158037573 * b
    m = L - 0.1055613458 * a - 0.0638541728 * b
    s = L - 0.0894841775 * a - 1.291485548 * b
    l, m, s = (l ** 3, m ** 3, s ** 3)
    return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s)

def lch(v):
    return (v[0], math.hypot(v[1], v[2]), math.atan2(v[2], v[1]))

def from_lch(L, C, h):
    return (L, C * math.cos(h), C * math.sin(h))

def in_gamut(v):
    return all((-1e-08 <= x <= 1.00000001 for x in lab_rgb(v)))

def gamut_clamp(L, C, h):
    v = from_lch(clamp(L), C, h)
    if in_gamut(v):
        return v
    lo, hi = (0.0, C)
    for _ in range(16):
        mid = (lo + hi) / 2
        if in_gamut(from_lch(clamp(L), mid, h)):
            lo = mid
        else:
            hi = mid
    return from_lch(clamp(L), lo, h)

MAX_CHROMA_CACHE = {}

def max_chroma(lightness, hue):
    key = (round(lightness, 3), round(hue, 3))
    if key not in MAX_CHROMA_CACHE:
        low, high = 0.0, 0.5
        for _ in range(16):
            middle = (low + high) / 2
            if in_gamut(from_lch(clamp(lightness), middle, hue)):
                low = middle
            else:
                high = middle
        MAX_CHROMA_CACHE[key] = low
    return MAX_CHROMA_CACHE[key]

def relative_chroma(v):
    L, C, hue = lch(v)
    if C < 1e-4:
        return 0.0
    maximum = max_chroma(L, hue)
    return min(1.0, C / maximum) if maximum > 0 else 0.0

def with_lightness(v, new_lightness):
    L, C, hue = lch(v)
    if C < 1e-4:
        return gamut_clamp(new_lightness, 0.0, hue)
    # Never duller than before: blues lose gamut as they lighten, so holding
    # relative chroma alone would grey them out. Only the gamut may cut C.
    new_chroma = max(C, min(RELATIVE_CHROMA_CAP, relative_chroma(v)) * max_chroma(new_lightness, hue))
    return gamut_clamp(new_lightness, new_chroma, hue)

def hexlab(v):
    rgb = lab_rgb(v)
    return '#' + ''.join(('%02X' % round(clamp(gam(c)) * 255) for c in rgb))

def parsehex(h):
    return rgb_lab(tuple((int(h[i:i + 2], 16) for i in (1, 3, 5))))

def mix(a, b, t):
    return tuple((x * (1 - t) + y * t for x, y in zip(a, b)))

def adjust(v, mi, ma, ms):
    L, C, h = lch(v)
    L = clamp(L, mi / 255, ma / 255)
    adjusted = with_lightness(v, L)
    if C >= 1e-4:
        adjusted_l, adjusted_c, adjusted_h = lch(adjusted)
        adjusted = gamut_clamp(adjusted_l, max(adjusted_c, ms / MIN_CHROMA_SCALE), adjusted_h)
    return adjusted

def ylab(v):
    r, g, b = lab_rgb(v)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def ratio(a, b):
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)

def composite_y(surface, panel_alpha, region_y):
    # The contrast background: the surface over the blurred wallpaper in linear light.
    return ylab(parsehex(surface)) * panel_alpha + region_y * (1 - panel_alpha)

def trim_surface_for_white(surface, panel_alpha, region_y):
    # Steps the glass down in lightness (hue and chroma held) until white reaches the floor or the trim limit.
    L, C, hue = lch(parsehex(surface))
    lowest = max(SURFACE_TRIM_MIN_L, L - SURFACE_TRIM_MAX_DROP)
    trimmed = surface
    drop_steps = 0
    while ratio(WHITE_Y, composite_y(trimmed, panel_alpha, region_y)) < CONTRAST_FLOOR + 0.02:
        if L - (drop_steps + 1) * SURFACE_TRIM_STEP < lowest - 1e-9:
            break
        drop_steps += 1
        trimmed = hexlab(gamut_clamp(L - drop_steps * SURFACE_TRIM_STEP, C, hue))
    return trimmed

TEXT_HEX = '#F4FAEE'  # Light UI text; dark and dim schemes never draw dark text or buttons.
TEXT_Y = ylab(parsehex(TEXT_HEX))
TEXT_CONTRAST_FLOOR = 3.0  # Light text on the tint fill; 4.5 pinned peach tints on bright wallpapers to rust brown.
BRIGHT_TEXT_Y = ylab(parsehex(BRIGHT_TEXT_Y_HEX))
WHITE_Y = ylab(parsehex('#FFFFFF'))
SUPPORT_LIFT_L = 0.65

def lift_support(v, light_text):
    # Light-text schemes (dark, dim, bright) never draw support colours darker than this.
    if light_text and lch(v)[0] < SUPPORT_LIFT_L:
        return with_lightness(v, SUPPORT_LIFT_L)
    return v

def fill_alpha_for(scheme, style, tone):
    # Mirrors AppTheme.activeFillColor: the alpha of the selected-state fill the shell draws.
    if scheme == 'dim' or (scheme == 'light' and style == 'liquid'):
        return 0.34
    return 0.72 if style == 'liquid' and tone == 'light' else 0.32

def readable_tint(tint_hex, background_y, fill_alpha):
    # Light text sits on the tint wash, so keep the highest tint lightness that stays readable.
    tint = parsehex(tint_hex)

    def fill_ratio(value):
        fill_y = ylab(value) * fill_alpha + background_y * (1 - fill_alpha)
        return ratio(TEXT_Y, fill_y)

    def passes(lightness):
        return fill_ratio(parsehex(hexlab(with_lightness(tint, lightness)))) >= TEXT_CONTRAST_FLOOR
    if fill_ratio(tint) >= TEXT_CONTRAST_FLOOR:
        return tint_hex
    if not passes(0.25):
        return hexlab(with_lightness(tint, 0.25))
    low, high = 0.25, lch(tint)[0]
    for _ in range(16):
        mid = (low + high) / 2
        if passes(mid):
            low = mid
        else:
            high = mid
    return hexlab(with_lightness(tint, low))

def ensure_contrast(v, background_y, rat, direction=None):
    rat += 0.02
    L, C, h = lch(v)
    y = ylab(v)
    if ratio(y, background_y) >= rat:
        return v
    # Dark panels brighten, bright panels darken; the middle range tries brightening first.
    brighten = direction == 'brighten' if direction else background_y < 0.18 or 0.18 <= background_y <= 0.45
    if direction is None and 0.18 <= background_y <= 0.45:
        bright_end = with_lightness(v, 1.0)
        dark_end = with_lightness(v, 0.2)
        if ratio(ylab(bright_end), background_y) < rat and ratio(ylab(dark_end), background_y) >= rat:
            brighten = False
    target = 1.0 if brighten else 0.2
    extreme = with_lightness(v, target)
    if ratio(ylab(extreme), background_y) < rat:
        return extreme
    low, high = sorted((L, target))
    for _ in range(16):
        mid = (low + high) / 2
        good = ratio(ylab(with_lightness(v, mid)), background_y) >= rat
        if target > L:
            if good:
                high = mid
            else:
                low = mid
        elif good:
            low = mid
        else:
            high = mid
    return with_lightness(v, (low + high) / 2)

def distance(a, b):
    return abs((a - b + math.pi) % (2 * math.pi) - math.pi)

def kmeans(cluster_points):
    rng = random.Random(0)
    centers = [cluster_points[rng.randrange(len(cluster_points))]]
    while len(centers) < CLUSTER_COUNT:
        distances = []
        for point in cluster_points:
            nearest_distance = float('inf')
            point_l, point_a, point_b = point
            for center in centers:
                dx = point_l - center[0]
                dy = point_a - center[1]
                dz = point_b - center[2]
                candidate_distance = dx * dx + dy * dy + dz * dz
                if candidate_distance < nearest_distance:
                    nearest_distance = candidate_distance
            distances.append(nearest_distance)
        total = sum(distances)
        if total <= 0:
            centers.append(cluster_points[len(centers) % len(cluster_points)])
        else:
            threshold = rng.random() * total
            accumulated = 0
            for point, point_distance in zip(cluster_points, distances):
                accumulated += point_distance
                if accumulated >= threshold:
                    centers.append(point)
                    break

    labels = [0] * len(cluster_points)
    previous = None
    for _ in range(KMEANS_ITERATIONS):
        sums = [[0.0, 0.0, 0.0, 0] for _ in centers]
        for point_index, point in enumerate(cluster_points):
            best_index = 0
            center = centers[0]
            dx = point[0] - center[0]
            dy = point[1] - center[1]
            dz = point[2] - center[2]
            best_distance = dx * dx + dy * dy + dz * dz
            for center_index in range(1, len(centers)):
                center = centers[center_index]
                dx = point[0] - center[0]
                dy = point[1] - center[1]
                dz = point[2] - center[2]
                candidate_distance = dx * dx + dy * dy + dz * dz
                if candidate_distance < best_distance:
                    best_index = center_index
                    best_distance = candidate_distance
            labels[point_index] = best_index
            cluster_sum = sums[best_index]
            cluster_sum[0] += point[0]
            cluster_sum[1] += point[1]
            cluster_sum[2] += point[2]
            cluster_sum[3] += 1
        new_centers = [tuple(cluster_sum[q] / cluster_sum[3] for q in range(3)) if cluster_sum[3] else centers[index] for index, cluster_sum in enumerate(sums)]
        if new_centers == centers:
            break
        changed = labels != previous
        previous = labels.copy()
        centers = new_centers
        if not changed:
            break
    members = [[] for _ in centers]
    for point, label in zip(cluster_points, labels):
        members[label].append(point)
    return members

def cluster_stats(members):
    clusters = []
    for points in members:
        if not points:
            continue
        lightness_sum = chroma_sum = hue_x = hue_y = 0.0
        for point in points:
            lightness, chroma, hue = lch(point)
            lightness_sum += lightness
            # Mean member chroma retains saturation; chroma of the centroid dulls it.
            chroma_sum += chroma
            hue_x += chroma * math.cos(hue)
            hue_y += chroma * math.sin(hue)
        clusters.append(((lightness_sum / len(points), chroma_sum / len(points), math.atan2(hue_y, hue_x)), len(points)))
    return clusters

def main():
    mode = os.environ['SAMPLER_MODE']
    scheme = os.environ['SAMPLER_SCHEME']
    style = os.environ.get('SAMPLER_STYLE', 'liquid')
    raw_bytes = open(os.environ['SAMPLER_RAW'], 'rb').read()
    pixels = [tuple(raw_bytes[i:i + 3]) for i in range(0, len(raw_bytes), 3)]
    pixel_labs = [rgb_lab(pixel) for pixel in pixels]
    cluster_points = pixel_labs[::SAMPLE_STRIDE]
    clusters = cluster_stats(kmeans(cluster_points))
    x, y, w, h = map(float, os.environ['SAMPLER_REGION'].split(','))
    x0 = int(x * 96)
    y0 = int(y * 54)
    x1 = max(x0 + 1, int((x + w) * 96))
    y1 = max(y0 + 1, int((y + h) * 54))
    region_pixels = [pixels[j * 96 + i] for j in range(y0, min(y1, 54)) for i in range(x0, min(x1, 96))]
    region_luma = sum((0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in region_pixels)) / len(region_pixels)
    region_y = sum((0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b) for r, g, b in region_pixels)) / len(region_pixels)
    tone = 'light' if region_luma >= 100 else 'dark'
    region_labs = [pixel_labs[j * 96 + i] for j in range(y0, min(y1, 54)) for i in range(x0, min(x1, 96))]
    region_chromas = [lch(v)[1] for v in region_labs]
    mean_chroma = sum(region_chromas) / len(region_chromas)
    sx = sum((c * math.cos(lch(v)[2]) for v, c in zip(region_labs, region_chromas) if c >= 0.02))
    sy = sum((c * math.sin(lch(v)[2]) for v, c in zip(region_labs, region_chromas) if c >= 0.02))
    base = os.environ['SAMPLER_BASE']
    if os.environ['SAMPLER_BASE_MODE'] == 'auto':
        C = min(0.032, 0.5 * mean_chroma) if mean_chroma >= 0.015 else 0.0
        base = hexlab(gamut_clamp(0.27 if tone == 'dark' else 0.25, C, math.atan2(sy, sx) if sx or sy else 0.0))
    slots = {k: (-1.0, None) for k in ('dominant', 'vivid', 'content', 'neutral', 'chromatic')}

    def consider(k, score, v):
        if score > slots[k][0]:
            slots[k] = (score, hexlab(v))
    for (L, C, hue), n in clusters:
        if not 0.25 <= L <= 0.95:
            continue
        v = gamut_clamp(L, C, hue)
        saturation = C * SAT_SCALE
        balance = max(0.18, 1 - abs(L - 0.68) / 0.75)
        area = n
        consider('dominant', area * (saturation + 20) * balance, v)
        consider('vivid', area * (saturation + 62) * balance, v)
        consider('content', area * (saturation + 36) * (1 if L > 0.4 else 0.35), v)
        consider('neutral', area * (260 - saturation) * (1 if 0.45 < L < 0.88 else 0.25), v)
        if C >= 0.03:
            consider('chromatic', area * (saturation + 18) * balance, v)
    chromatic = slots['chromatic'][1] or slots['dominant'][1] or '#8FEA63'
    vivid = slots['vivid'][1] or chromatic
    content = slots['content'][1] or chromatic
    neutral = slots['neutral'][1] or '#6D746B'
    dominant = slots['dominant'][1] or '#8FEA63'

    def adjhex(hh, a, b, c):
        return hexlab(adjust(parsehex(hh), a, b, c))
    if mode in ('content', 'fidelity'):
        primary = adjhex(content, 74, 204, 26 if mode == 'fidelity' else 38)
    elif mode == 'expressive':
        primary = adjhex(vivid, 84, 214, 62)
    elif mode == 'fruit':
        primary = adjhex(hexlab(mix(parsehex(vivid), parsehex('#FFD166'), 0.22)), 82, 214, 58)
    elif mode == 'monochrome':
        primary = adjhex(neutral, 94, 196, 0)
    elif mode == 'neutral':
        primary = adjhex(hexlab(mix(parsehex(chromatic), parsehex(neutral), 0.62)), 86, 198, 18)
    elif mode == 'rainbow':
        primary = adjhex(vivid, 86, 218, 70)
    else:
        primary = adjhex(chromatic, 82, 208, 34)
    # 219 keeps light wallpaper colours (peach L~0.83) intact; 190 darkened them and inflated chroma into burnt orange.
    neutral = adjhex(neutral, 84, 219, 0 if mode == 'monochrome' else 8)
    # Light text on the panel: dark, dim, and the bright liquid light glass. Only classic light draws dark text.
    light_text = scheme in ('dark', 'dim') or (scheme == 'light' and style == 'liquid')
    if style == 'classic':
        if scheme == 'dark':
            surface_mix = lch(mix(parsehex(neutral), parsehex(base), 0.62))
            surface = hexlab(gamut_clamp(clamp(surface_mix[0], *CLASSIC_DARK_L), min(surface_mix[1], CLASSIC_DARK_MAX_C), surface_mix[2]))
        else:
            surface_mix = lch(mix(parsehex(neutral), parsehex(base), 0.5))
            if scheme == 'light':
                surface = hexlab(gamut_clamp(CLASSIC_LIGHT_L, min(surface_mix[1], CLASSIC_LIGHT_MAX_C), surface_mix[2]))
            else:
                surface = hexlab(gamut_clamp(DIM_SURFACE_L, min(surface_mix[1], DIM_SURFACE_MAX_C), surface_mix[2]))
        panel_alpha = 1.0
    elif scheme in ('light', 'dim'):
        surface_mix = lch(mix(parsehex(neutral), parsehex(base), 0.5))
        if scheme == 'light':
            # Bright glass: as light as possible while the light text still passes; dark wallpapers keep the
            # brightest glass, bright wallpapers step the glass down (hue and chroma held) until it passes.
            bright_L = BRIGHT_SURFACE_L
            while True:
                surface = hexlab(gamut_clamp(bright_L, min(surface_mix[1], BRIGHT_SURFACE_MAX_C), surface_mix[2]))
                panel_alpha = BRIGHT_PANEL_ALPHA
                background_y = composite_y(surface, panel_alpha, region_y)
                if ratio(BRIGHT_TEXT_Y, background_y) >= CONTRAST_FLOOR or bright_L <= BRIGHT_SURFACE_MIN_L:
                    break
                bright_L = max(BRIGHT_SURFACE_MIN_L, bright_L - 0.02)
        else:
            surface = hexlab(gamut_clamp(DIM_SURFACE_L, min(surface_mix[1], DIM_SURFACE_MAX_C), surface_mix[2]))
            panel_alpha = DIM_PANEL_ALPHA
    else:
        surface = adjhex(hexlab(mix(parsehex(neutral), parsehex(base), 0.72 if tone == 'light' else 0.62)), 46 if tone == 'light' else 54, 96 if tone == 'light' else 116, 0)
        panel_alpha = 0.78 if tone == 'light' else 0.58
    # White is the brightest accent; when even white falls short over the panel, the glass gives way slightly.
    if light_text:
        surface = trim_surface_for_white(surface, panel_alpha, region_y)
    # Contrast uses the surface composited over blurred wallpaper in linear light.
    background_y = composite_y(surface, panel_alpha, region_y)
    pre = parsehex(primary)
    # Tint is a translucent wash, so it uses the pre-contrast primary without a floor.
    tint = hexlab(mix(pre, parsehex(neutral), 0.55))
    if light_text:
        tint = readable_tint(tint, background_y, fill_alpha_for(scheme, style, tone))
    contrast_direction = 'brighten' if light_text else 'darken'
    if light_text:
        if lch(pre)[0] < 0.70:
            pre = with_lightness(pre, 0.70)
    elif lch(pre)[0] > 0.62:
        pre = with_lightness(pre, 0.62)
    primary = hexlab(ensure_contrast(pre, background_y, CONTRAST_FLOOR, contrast_direction))

    def rotate(v, degrees):
        L, C, hue = lch(v)
        rotated_hue = hue + math.radians(degrees)
        if C < 1e-4:
            return gamut_clamp(L, 0.0, rotated_hue)
        rotated_chroma = min(RELATIVE_CHROMA_CAP, relative_chroma(v)) * max_chroma(L, rotated_hue)
        return gamut_clamp(L, rotated_chroma, rotated_hue)

    def wallpaper_pick(avoid):
        cand = []
        for (L, C, hue), n in clusters:
            if C >= 0.04 and 0.3 <= L <= 0.92 and all((distance(hue, a) >= math.radians(60) for a in avoid)):
                cand.append((n * C, gamut_clamp(L, C, hue)))
        return max(cand, key=lambda p: p[0])[1] if cand else None
    if mode == 'monochrome':
        sec = adjhex(hexlab(mix(parsehex(neutral), parsehex('#FFFFFF'), 0.16)), 96, 204, 0)
        ter = adjhex(hexlab(mix(parsehex(neutral), parsehex('#000000'), 0.18)), 72, 184, 0)
    elif mode in ('rainbow', 'expressive', 'tonal'):
        bounds = (86, 218, 70) if mode == 'rainbow' else (84, 214, 62) if mode == 'expressive' else (82, 206, 24)
        pick = wallpaper_pick([lch(parsehex(primary))[2]])
        sec = adjhex(hexlab(pick if pick else rotate(parsehex(primary), 120)), *bounds)
        if mode == 'expressive':
            ter = adjhex(hexlab(mix(parsehex(primary), parsehex('#F26D6D'), 0.32)), 82, 214, 48)
        else:
            avoid = [lch(parsehex(primary))[2], lch(parsehex(sec))[2]]
            pick = wallpaper_pick(avoid)
            ter = adjhex(hexlab(pick if pick else rotate(parsehex(primary), -120)), 82, 210, 34)
    elif mode == 'fruit':
        sec = adjhex(hexlab(mix(parsehex(primary), parsehex('#78E6B0'), 0.36)), 82, 212, 46)
        ter = adjhex(hexlab(mix(parsehex(primary), parsehex('#F26D6D'), 0.26)), 82, 212, 48)
    else:
        sec = adjhex(hexlab(mix(parsehex(primary), parsehex(neutral), 0.38)), 82, 206, 24)
        ter = adjhex(hexlab(mix(rotate(parsehex(primary), 120), parsehex(neutral), 0.22)), 82, 210, 34)
    # Support colours use two thirds of the text target (the non-text threshold).
    st = CONTRAST_FLOOR * 0.667
    sec = hexlab(ensure_contrast(lift_support(parsehex(sec), light_text), background_y, max(1.5, st), contrast_direction))
    ter = hexlab(ensure_contrast(lift_support(parsehex(ter), light_text), background_y, max(1.5, st), contrast_direction))
    if not light_text:
        alt = hexlab(mix(parsehex(primary), parsehex('#000000'), 0.18))
    else:
        alt = adjhex(hexlab(mix(parsehex(primary), parsehex('#FFFFFF'), 0.2)), 98, 224, 0 if mode == 'monochrome' else 26)
    alt = hexlab(ensure_contrast(lift_support(parsehex(alt), light_text), background_y, CONTRAST_FLOOR, contrast_direction))
    if scheme == 'light' and style == 'liquid':
        brightness = BLUR_BRIGHT_BRIGHTNESS
        contrast = BLUR_BRIGHT_CONTRAST
        vibrancy = BLUR_BRIGHT_VIBRANCY
    elif scheme == 'light':
        brightness = BLUR_LIGHT_BRIGHTNESS
        contrast = BLUR_LIGHT_CONTRAST
        vibrancy = BLUR_LIGHT_SCHEME_VIBRANCY
    elif scheme == 'dim':
        brightness = BLUR_DIM_BRIGHTNESS
        contrast = BLUR_DIM_CONTRAST
        vibrancy = BLUR_DIM_VIBRANCY
    elif tone == 'dark':
        brightness = 1.0
        contrast = 0.9
        vibrancy = 0.18 if mean_chroma < 0.03 else 0.12
    else:
        t = clamp((region_luma - 100) / 155)
        brightness = 1 - 0.22 * t
        contrast = 0.88 - 0.1 * t
        vibrancy = 0.08
    status = f"Sampled {os.path.basename(os.environ['SAMPLER_IMAGE'])} · {mode} · {tone} · {ratio(ylab(parsehex(primary)), background_y):.2f}:1"
    if scheme in ('dim', 'light'):
        status += ' · ' + scheme
    if style == 'classic':
        status += ' · classic'
    out = [('accent', primary), ('accentAlt', alt), ('tint', tint), ('primary', primary), ('secondary', sec), ('tertiary', ter), ('neutral', neutral), ('surface', surface), ('tone', tone), ('luma', str(int(region_luma + 0.5))), ('contrast', '%.2f' % ratio(ylab(parsehex(primary)), background_y)), ('blurBrightness', '%.3f' % brightness), ('blurContrast', '%.3f' % contrast), ('blurVibrancy', '%.3f' % vibrancy), ('blurNoise', '%.3f' % BLUR_NOISE), ('mode', mode), ('base', base), ('baseMode', os.environ['SAMPLER_BASE_MODE']), ('scheme', scheme), ('style', style), ('source', os.environ['SAMPLER_IMAGE']), ('status', status)]
    print(''.join((k + '\t' + v + '\n' for k, v in out)), end='')
main()
PY
