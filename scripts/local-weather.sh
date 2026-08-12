#!/usr/bin/env bash
set -u

fail() {
  printf 'weather-error\t%s\n' "$1"
  exit 0
}

need() {
  command -v "$1" >/dev/null 2>&1 || fail "Missing $1"
}

variant_value() {
  sed -E "s/^\\(<'?([^'>,]+)'?>,?\\)$/\\1/; s/^\\(<([^>]+)>,?\\)$/\\1/; s/^\\(([^,]+),?\\)$/\\1/" | tr -d "'"
}

weather_kind() {
  case "$1" in
    0) printf 'clear' ;;
    1|2) printf 'partly' ;;
    3) printf 'cloud' ;;
    45|48) printf 'fog' ;;
    51|53|55|56|57|61|63|65|66|67|80|81|82) printf 'rain' ;;
    71|73|75|77|85|86) printf 'snow' ;;
    95|96|99) printf 'storm' ;;
    *) printf 'cloud' ;;
  esac
}

weather_summary() {
  case "$1" in
    0) printf 'Clear' ;;
    1) printf 'Mostly clear' ;;
    2) printf 'Partly cloudy' ;;
    3) printf 'Cloudy' ;;
    45|48) printf 'Fog' ;;
    51|53|55) printf 'Drizzle' ;;
    56|57) printf 'Freezing drizzle' ;;
    61|63|65) printf 'Rain' ;;
    66|67) printf 'Freezing rain' ;;
    71|73|75) printf 'Snow' ;;
    77) printf 'Snow grains' ;;
    80|81|82) printf 'Showers' ;;
    85|86) printf 'Snow showers' ;;
    95) printf 'Thunderstorm' ;;
    96|99) printf 'Storm' ;;
    *) printf 'Weather' ;;
  esac
}

need curl
need jq

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
LOCATION_CACHE="$CACHE_DIR/weather-location.tsv"
WEATHER_CACHE="$CACHE_DIR/weather-current.tsv"

valid_coords() {
  case "${1:-}" in
    "" | *[!0-9.-]* ) return 1 ;;
  esac
  case "${2:-}" in
    "" | *[!0-9.-]* ) return 1 ;;
  esac
  return 0
}

join_place() {
  printf '%s\n%s\n%s\n' "$1" "$2" "$3" \
    | sed '/^$/d' \
    | jq -R -r -s 'split("\n") | map(select(length > 0)) | join(", ")'
}

cache_location() {
  valid_coords "$lat" "$lon" || return 0
  mkdir -p "$CACHE_DIR" 2>/dev/null || return 0
  printf '%s\t%s\t%s\n' "$lat" "$lon" "${place:-Local}" > "$LOCATION_CACHE" 2>/dev/null || true
}

cached_weather() {
  [ -r "$WEATHER_CACHE" ] || return 1
  awk -F '\t' '$1 == "weather" && NF >= 6 { print; found = 1; exit } END { exit !found }' "$WEATHER_CACHE" 2>/dev/null
}

fail_weather() {
  cached_weather && exit 0
  fail "Weather unavailable"
}

refresh_weather_cache_async() {
  [ "${QUICKSHELL_WEATHER_REFRESH:-}" = "1" ] && return 0
  (QUICKSHELL_WEATHER_REFRESH=1 "$0" >/dev/null 2>&1 &)
}

get_env_location() {
  lat="${QUICKSHELL_WEATHER_LAT:-${WEATHER_LAT:-}}"
  lon="${QUICKSHELL_WEATHER_LON:-${WEATHER_LON:-}}"
  place="${QUICKSHELL_WEATHER_PLACE:-${WEATHER_PLACE:-Manual}}"
  valid_coords "$lat" "$lon" || return 1
  return 0
}

get_cached_location() {
  [ -r "$LOCATION_CACHE" ] || return 1

  local line
  line=$(sed -n '1p' "$LOCATION_CACHE" 2>/dev/null || true)
  lat=$(printf '%s' "$line" | awk -F '\t' '{print $1}')
  lon=$(printf '%s' "$line" | awk -F '\t' '{print $2}')
  place=$(printf '%s' "$line" | awk -F '\t' '{print $3}')
  valid_coords "$lat" "$lon" || return 1
  [ -n "${place:-}" ] || place="Cached"
  return 0
}

get_geoclue_location() {
  local helper_output
  if [ -x "/home/hyprhyunwoo/.config/quickshell/scripts/geoclue-helper" ]; then
    helper_output=$(/home/hyprhyunwoo/.config/quickshell/scripts/geoclue-helper quickshell 8 2>/dev/null || true)
    if [ -n "$helper_output" ]; then
      lat=$(printf '%s' "$helper_output" | awk -F '\t' '$1=="geo"{print $2; exit}')
      lon=$(printf '%s' "$helper_output" | awk -F '\t' '$1=="geo"{print $3; exit}')
      place=$(printf '%s' "$helper_output" | awk -F '\t' '$1=="geo"{print $4; exit}')
      if valid_coords "$lat" "$lon"; then
        [ -n "${place:-}" ] || place="Local"
        return 0
      fi
    fi
  fi

  command -v gdbus >/dev/null 2>&1 || return 1

  local client location
  client=$(
    gdbus call --system \
      --timeout 4 \
      --dest org.freedesktop.GeoClue2 \
      --object-path /org/freedesktop/GeoClue2/Manager \
      --method org.freedesktop.GeoClue2.Manager.GetClient 2>/dev/null \
      | sed -nE "s/.*objectpath '([^']+)'.*/\\1/p"
  )
  [ -n "${client:-}" ] || return 1

  gdbus call --system --timeout 4 --dest org.freedesktop.GeoClue2 --object-path "$client" \
    --method org.freedesktop.DBus.Properties.Set org.freedesktop.GeoClue2.Client DesktopId "<'quickshell'>" >/dev/null 2>&1 || true
  gdbus call --system --timeout 4 --dest org.freedesktop.GeoClue2 --object-path "$client" \
    --method org.freedesktop.DBus.Properties.Set org.freedesktop.GeoClue2.Client RequestedAccuracyLevel "<uint32 4>" >/dev/null 2>&1 || true
  gdbus call --system --timeout 6 --dest org.freedesktop.GeoClue2 --object-path "$client" \
    --method org.freedesktop.GeoClue2.Client.Start >/dev/null 2>&1 || return 1

  location=""
  for _ in 1 2 3 4 5 6; do
    location=$(
      gdbus call --system --timeout 4 --dest org.freedesktop.GeoClue2 --object-path "$client" \
        --method org.freedesktop.DBus.Properties.Get org.freedesktop.GeoClue2.Client Location 2>/dev/null \
        | sed -nE "s/.*objectpath '([^']+)'.*/\\1/p"
    )
    [ -n "${location:-}" ] && [ "$location" != "/" ] && break
    sleep 0.5
  done
  [ -n "${location:-}" ] && [ "$location" != "/" ] || return 1

  lat=$(
    gdbus call --system --timeout 4 --dest org.freedesktop.GeoClue2 --object-path "$location" \
      --method org.freedesktop.DBus.Properties.Get org.freedesktop.GeoClue2.Location Latitude 2>/dev/null | variant_value
  )
  lon=$(
    gdbus call --system --timeout 4 --dest org.freedesktop.GeoClue2 --object-path "$location" \
      --method org.freedesktop.DBus.Properties.Get org.freedesktop.GeoClue2.Location Longitude 2>/dev/null | variant_value
  )
  place=$(
    gdbus call --system --timeout 4 --dest org.freedesktop.GeoClue2 --object-path "$location" \
      --method org.freedesktop.DBus.Properties.Get org.freedesktop.GeoClue2.Location Description 2>/dev/null | variant_value
  )

  valid_coords "$lat" "$lon" || return 1
  [ -n "${place:-}" ] || place="Local"
  return 0
}

get_wifi_location() {
  command -v nmcli >/dev/null 2>&1 || return 1

  local scan access_points response
  scan=$(
    nmcli -t -f BSSID,SSID,SIGNAL dev wifi list --rescan yes 2>/dev/null \
      | awk -F: '
          {
            signal=$NF
            ssid=$(NF-1)
            bssid=$0
            sub(":" ssid ":" signal "$", "", bssid)
            gsub(/\\:/, ":", bssid)
            if (ssid ~ /_nomap$/) next
            if (bssid ~ /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/ && signal ~ /^[0-9]+$/)
              printf "%s\t%d\n", bssid, signal
          }' \
      | sort -u \
      | sed -n '1,12p'
  )
  [ "$(printf '%s\n' "$scan" | sed '/^$/d' | wc -l)" -ge 2 ] || return 1

  access_points=$(
    printf '%s\n' "$scan" \
      | jq -R -s '
          split("\n")
          | map(select(length > 0) | split("\t") | {
              macAddress: .[0],
              signalStrength: ((.[1] | tonumber) / 2 - 100 | floor)
            })
        '
  )

  response=$(
    jq -n --argjson aps "$access_points" '{
      considerIp: false,
      fallbacks: {
        ipf: false,
        lacf: false
      },
      wifiAccessPoints: $aps
    }' \
      | curl -fsS --max-time 8 --retry 1 \
          -A "quickshell-weather/1.0" \
          -H "Content-Type: application/json" \
          -d @- \
          "https://api.beacondb.net/v1/geolocate" 2>/dev/null
  ) || return 1

  lat=$(printf '%s' "$response" | jq -r '.location.lat // empty')
  lon=$(printf '%s' "$response" | jq -r '.location.lng // empty')
  valid_coords "$lat" "$lon" || return 1
  place="Wi-Fi"
  return 0
}

get_ip_location() {
  local response city region country

  response=$(
    curl -fsS --max-time 8 --retry 1 \
      "https://ipapi.co/json/" 2>/dev/null
  ) || response=""

  if [ -n "$response" ]; then
    lat=$(printf '%s' "$response" | jq -r '.latitude // empty')
    lon=$(printf '%s' "$response" | jq -r '.longitude // empty')
    city=$(printf '%s' "$response" | jq -r '.city // empty')
    region=$(printf '%s' "$response" | jq -r '.region // empty')
    country=$(printf '%s' "$response" | jq -r '.country_name // empty')
    if valid_coords "$lat" "$lon"; then
      place=$(join_place "$city" "$region" "$country")
      [ -n "${place:-}" ] || place="IP"
      return 0
    fi
  fi

  response=$(
    curl -fsS --max-time 8 --retry 1 \
      "https://ipwho.is/" 2>/dev/null
  ) || return 1

  lat=$(printf '%s' "$response" | jq -r '.latitude // empty')
  lon=$(printf '%s' "$response" | jq -r '.longitude // empty')
  city=$(printf '%s' "$response" | jq -r '.city // empty')
  region=$(printf '%s' "$response" | jq -r '.region // empty')
  country=$(printf '%s' "$response" | jq -r '.country // empty')
  valid_coords "$lat" "$lon" || return 1
  place=$(join_place "$city" "$region" "$country")
  [ -n "${place:-}" ] || place="IP"
  return 0
}

lat=""
lon=""
place=""

if [ "${QUICKSHELL_WEATHER_REFRESH:-}" != "1" ] && cached_weather; then
  refresh_weather_cache_async
  exit 0
fi

get_env_location || get_cached_location || get_geoclue_location || get_wifi_location || get_ip_location || fail "Location unavailable"
cache_location

response=$(
  curl -fsS --max-time 8 --retry 1 \
    "https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=temperature_2m,weather_code,precipitation,rain,showers,snowfall&timezone=auto" 2>/dev/null
) || fail_weather

temp=$(printf '%s' "$response" | jq -r '.current.temperature_2m // empty')
code=$(printf '%s' "$response" | jq -r '.current.weather_code // empty')
[ -n "$temp" ] && [ -n "$code" ] || fail_weather

kind=$(weather_kind "$code")
summary=$(weather_summary "$code")
[ -n "${place:-}" ] || place="Local"

weather_line=$(printf 'weather\t%s\t%s\t%s\t%s\t%s' "$temp" "$code" "$kind" "$summary" "$place")
mkdir -p "$CACHE_DIR" 2>/dev/null || true
printf '%s\n' "$weather_line" > "$WEATHER_CACHE" 2>/dev/null || true
printf '%s\n' "$weather_line"
