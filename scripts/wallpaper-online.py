#!/usr/bin/env python3
"""Search online wallpaper sources and print one JSON object.

Contracts: plans/wallpaper-online-sources.md (contracts 1 and 5). Output shape, error codes and
env-var keys are fixed by that contract; other agents build the QML side against it.
"""

import argparse
import concurrent.futures
import hashlib
import http.client
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import namedtuple
from pathlib import Path


USER_AGENT = "gaia-shell/1.0 (Quickshell wallpaper board)"
CACHE_DIR = Path.home() / ".cache" / "quickshell" / "wallpaper-online"
THUMB_DIR_NAME = "thumbs"
CACHE_PRUNE_AGE = 2 * 86400
CACHE_PRUNE_IDLE = 3600
SEARCH_TTL = 20 * 60
FEED_TTL = 6 * 3600
SUGGEST_TTL = 7 * 86400
THUMB_WIDTH = 480
THUMB_LIMIT = 12
THUMB_PARALLEL = 4
THUMB_TIMEOUT = 20
MAGICK = "/usr/bin/magick"
PAGE_SIZE = 24
OPENVERSE_PAGE_SIZE = 20
SHORT_TIMEOUT = 12
LONG_TIMEOUT = 25
DEFAULT_RETRY_AFTER = 60
SCREEN_MIN_WIDTH = 1920
CLEVELAND_MIN_WIDTH = 1500
SCREEN_MIN_RATIO = 1.6
SCREEN_MAX_RATIO = 1.9
LANDSCAPE_MIN_RATIO = 1.25
ANY_MIN_LONG_EDGE = 1280
FIT_MODES = ("screen", "landscape", "any")
SUGGEST_TIMEOUT = 8
ALLOWED_EXTENSIONS = ("jpg", "png", "webp")

Options = namedtuple("Options", "source query sort page seed fit topics wallhaven_tag", defaults=("screen", (), ""))
Call = namedtuple("Call", "url headers timeout")
# feed: no server-side search, so --query is applied to title/credit locally.
# key_required=False with a key_env means the key is optional.
Source = namedtuple("Source", "build parse feed min_width key_env key_required", defaults=("", False))


def to_int(value):
    try:
        return int(value)
    except (TypeError, ValueError):
        return 0


def clean_id(raw):
    text = re.sub(r"[^A-Za-z0-9_-]", "_", str(raw))[:64]
    return text or "item"


def extension_of(url):
    path = urllib.parse.urlparse(url).path
    ext = os.path.splitext(path)[1].lstrip(".").lower()
    if ext == "jpeg":
        ext = "jpg"
    return ext if ext in ALLOWED_EXTENSIONS else "jpg"


def make_entry(raw_id, title, credit, full, thumb, width, height, size, page="", tags=()):
    return {
        "id": clean_id(raw_id),
        "title": str(title or ""),
        "credit": str(credit or ""),
        "full": full,
        "thumb": thumb or full,
        "width": to_int(width),
        "height": to_int(height),
        "size": to_int(size),
        "ext": extension_of(full),
        "page": str(page or ""),
        "tags": [str(tag) for tag in tags if tag],
    }


def make_call(url, timeout=SHORT_TIMEOUT, extra_headers=None):
    headers = {"User-Agent": USER_AGENT}
    if extra_headers:
        headers.update(extra_headers)
    return Call(url, headers, timeout)


def parse_resolution(text):
    parts = str(text or "").split("x")
    if len(parts) != 2:
        return 0, 0
    return to_int(parts[0]), to_int(parts[1])


# --- topics ----------------------------------------------------------------
# Per source: "q" = terms appended to the user's query, "categories"/"colors" = Wallhaven filter
# params, "words" = title/credit keywords that feed sources filter on (empty = keep everything).
# A (source, topic) pair with no entry is unsupported and makes no request.

NATURE_WORDS = (
    "nature", "mountain", "mountains", "forest", "forests", "lake", "lakes", "river", "waterfall",
    "valley", "meadow", "flower", "flowers", "glacier", "canyon", "ocean", "sea", "beach", "coast",
    "island", "desert", "wildlife", "volcano", "reef", "cliff", "woods", "landscape",
)
CITY_WORDS = (
    "city", "cityscape", "skyline", "street", "streets", "bridge", "tower", "downtown", "urban",
    "town", "village", "skyscraper", "building", "buildings", "harbor", "station",
)
SPACE_WORDS = (
    "space", "galaxy", "nebula", "star", "stars", "planet", "moon", "mars", "saturn", "jupiter",
    "comet", "orbit", "astronaut", "telescope", "cosmos", "milky way", "solar",
)
ART_WORDS = (
    "art", "artwork", "painting", "paintings", "mural", "sketch", "canvas", "illustration",
    "drawing", "portrait",
)
MINIMAL_WORDS = ("minimal", "minimalist", "minimalism", "simple", "geometric", "abstract")
DARK_WORDS = ("night", "dark", "darkness", "midnight", "shadow", "shadows", "black", "noir")
ANIMAL_WORDS = (
    "animal", "animals", "bird", "birds", "dog", "dogs", "cat", "cats", "fox", "foxes", "bear", "bears",
    "wolf", "wolves", "horse", "horses", "deer", "owl", "owls", "eagle", "lion", "tiger", "elephant",
    "whale", "penguin", "butterfly", "squirrel", "rabbit",
)

TOPICS = {
    "nature": {"label": "Nature", "sources": {
        "wallhaven": {"q": "nature"},
        "commons": {"q": "nature"},
        "openverse": {"q": "nature"},
        "cleveland": {"q": "landscape"},
        "unsplash": {"q": "nature"},
        "pexels": {"q": "nature"},
        "bing": {"words": NATURE_WORDS},
        "spotlight": {"words": NATURE_WORDS},
    }},
    "city": {"label": "City", "sources": {
        "wallhaven": {"q": "city"},
        "commons": {"q": "cityscape"},
        "openverse": {"q": "city"},
        "unsplash": {"q": "city"},
        "pexels": {"q": "city"},
        "bing": {"words": CITY_WORDS},
        "spotlight": {"words": CITY_WORDS},
    }},
    "space": {"label": "Space", "sources": {
        "wallhaven": {"q": "space"},
        "commons": {"q": "galaxy nebula"},
        "openverse": {"q": "galaxy nebula"},
        "unsplash": {"q": "space"},
        "pexels": {"q": "space"},
        "bing": {"words": SPACE_WORDS},
        "spotlight": {"words": SPACE_WORDS},
        "apod": {"words": ()},
    }},
    "anime": {"label": "Anime", "sources": {
        "wallhaven": {"categories": "010"},
    }},
    "art": {"label": "Art", "sources": {
        "wallhaven": {"q": "artwork"},
        "commons": {"q": "painting"},
        "openverse": {"q": "painting"},
        "cleveland": {},
        "unsplash": {"q": "painting"},
        "pexels": {"q": "painting"},
        "bing": {"words": ART_WORDS},
        "spotlight": {"words": ART_WORDS},
    }},
    "minimal": {"label": "Minimal", "sources": {
        "wallhaven": {"q": "minimal"},
        "commons": {"q": "minimalism"},
        "openverse": {"q": "minimal"},
        "unsplash": {"q": "minimal"},
        "pexels": {"q": "minimal"},
        "bing": {"words": MINIMAL_WORDS},
        "spotlight": {"words": MINIMAL_WORDS},
    }},
    "dark": {"label": "Dark", "sources": {
        "wallhaven": {"colors": "000000"},
        "commons": {"q": "night"},
        "openverse": {"q": "night"},
        "unsplash": {"q": "night"},
        "pexels": {"q": "night"},
        "bing": {"words": DARK_WORDS},
        "spotlight": {"words": DARK_WORDS},
    }},
    "animals": {"label": "Animals", "sources": {
        "wallhaven": {"q": "animal"},
        "commons": {"q": "animals"},
        "openverse": {"q": "animal"},
        "cleveland": {"q": "animal"},
        "unsplash": {"q": "animal"},
        "pexels": {"q": "animal"},
        "bing": {"words": ANIMAL_WORDS},
        "spotlight": {"words": ANIMAL_WORDS},
    }},
}


def topic_mapping(source, topic):
    return TOPICS[topic]["sources"].get(source)


def unsupported_topic(options):
    return any(topic_mapping(options.source, topic) is None for topic in options.topics)


def topic_query(source, options):
    """The user's query followed by each active topic's search terms; every topic applies (AND)."""
    terms = [options.query] + [(topic_mapping(source, topic) or {}).get("q", "") for topic in options.topics]
    return " ".join(term for term in terms if term)


def topic_filter(options, entries):
    """Keeps the entries whose title or credit names a keyword of every active feed topic."""
    for topic in options.topics:
        words = (topic_mapping(options.source, topic) or {}).get("words")
        if words:
            pattern = re.compile(r"\b(?:" + "|".join(re.escape(word) for word in words) + r")\b", re.IGNORECASE)
            entries = [entry for entry in entries if pattern.search(entry["title"] + " " + entry["credit"])]
    return entries


# --- wallhaven -------------------------------------------------------------

WALLHAVEN_SORTS = ("toplist", "date_added", "random")
WALLHAVEN_FIT_PARAMS = {
    "screen": {"atleast": "1920x1080", "ratios": "16x9"},
    "landscape": {"atleast": "1920x1080", "ratios": "landscape"},
    "any": {"atleast": "1280x720"},
}


def build_wallhaven(options, key):
    params = {
        "purity": "100",
        "categories": "111",
        **WALLHAVEN_FIT_PARAMS[options.fit],
        "page": str(options.page),
    }
    for topic in options.topics:
        mapping = topic_mapping("wallhaven", topic) or {}
        params.update({name: mapping[name] for name in ("categories", "colors") if name in mapping})
    # A tag id replaces the text query: topic terms appended to it would break the id match.
    query = "id:" + options.wallhaven_tag if options.wallhaven_tag else topic_query("wallhaven", options)
    if query:
        params["q"] = query
        params["sorting"] = "relevance"
    else:
        sort = options.sort if options.sort in WALLHAVEN_SORTS else "toplist"
        params["sorting"] = sort
        if sort == "toplist":
            params["topRange"] = "1M"
        if sort == "random" and options.seed:
            params["seed"] = options.seed
    return [make_call("https://wallhaven.cc/api/v1/search?" + urllib.parse.urlencode(params))]


def parse_wallhaven(options, bodies):
    body = bodies[0]
    entries = []
    for item in body.get("data", []):
        full = item.get("path")
        if not full:
            continue
        width, height = parse_resolution(item.get("resolution"))
        thumb = (item.get("thumbs") or {}).get("large")
        entries.append(make_entry(
            item.get("id"), "", "", full, thumb, width, height, item.get("file_size"), page=item.get("url"),
        ))
    meta = body.get("meta") or {}
    return {
        "entries": entries,
        "hasMore": to_int(meta.get("current_page")) < to_int(meta.get("last_page")),
        "seed": str(meta.get("seed") or ""),
        # Count across all pages; reported as "hidden" when this page is empty after the fit filter.
        "total": to_int(meta.get("total")),
    }


# --- commons ---------------------------------------------------------------

COMMONS_FILTER = "filetype:bitmap filew:>1919"
COMMONS_FEATURED = "incategory:Featured_pictures_on_Wikimedia_Commons"
COMMONS_MAX_ORIGINAL_WIDTH = 4000
COMMONS_FULL_WIDTH = 3840


def build_commons(options, key):
    terms = topic_query("commons", options)
    if terms:
        search = terms + " " + COMMONS_FILTER
    else:
        search = COMMONS_FEATURED + " " + COMMONS_FILTER
    params = {
        "action": "query",
        "format": "json",
        "generator": "search",
        "gsrnamespace": "6",
        "gsrlimit": str(PAGE_SIZE),
        "gsroffset": str((options.page - 1) * PAGE_SIZE),
        "prop": "imageinfo",
        "iiprop": "url|size|mime",
        "iiurlwidth": "640",
        "gsrsearch": search,
    }
    if not terms:
        params["gsrsort"] = "random"
    return [make_call("https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode(params))]


def commons_full_url(original, thumb, width):
    if width <= COMMONS_MAX_ORIGINAL_WIDTH:
        return original
    sized = re.sub(r"/\d+px-", f"/{COMMONS_FULL_WIDTH}px-", thumb, count=1)
    return sized if sized != thumb else original


def commons_title(raw_title):
    title = raw_title[len("File:"):] if raw_title.startswith("File:") else raw_title
    root, dot, _ext = title.rpartition(".")
    return root if dot else title


def parse_commons(options, bodies):
    body = bodies[0]
    if "error" in body:
        raise ValueError("commons error response")
    pages = (body.get("query") or {}).get("pages") or {}
    entries = []
    for page in sorted(pages.values(), key=lambda page: page.get("index", 0)):
        infos = page.get("imageinfo") or []
        if not infos:
            continue
        info = infos[0]
        if info.get("mime") not in ("image/jpeg", "image/png"):
            continue
        width = to_int(info.get("width"))
        original = info.get("url", "")
        thumb = info.get("thumburl") or original
        full = commons_full_url(original, thumb, width)
        entries.append(make_entry(
            page.get("pageid"),
            commons_title(page.get("title", "")),
            "",
            full,
            thumb,
            width,
            info.get("height"),
            info.get("size"),
            page=info.get("descriptionurl"),
        ))
    return {"entries": entries, "hasMore": "continue" in body, "seed": ""}


# --- openverse -------------------------------------------------------------

def openverse_credit(item):
    creator = item.get("creator") or ""
    license_name = (item.get("license") or "").upper()
    license_text = " ".join(part for part in (license_name, item.get("license_version") or "") if part)
    return " · ".join(part for part in (creator, license_text) if part)


def openverse_thumb(full, thumbnail):
    # Openverse's own thumbnail proxy answers 424 for Wikimedia-hosted images (measured 2026-10-21);
    # Commons' Special:FilePath with width is the working replacement for those.
    parsed = urllib.parse.urlparse(full)
    if parsed.netloc == "upload.wikimedia.org" and "/wikipedia/commons/" in parsed.path:
        name = urllib.parse.unquote(parsed.path.rsplit("/", 1)[-1])
        return "https://commons.wikimedia.org/wiki/Special:FilePath/" + urllib.parse.quote(name) + "?width=640"
    return thumbnail


def build_openverse(options, key):
    params = {
        "q": topic_query("openverse", options) or "landscape",
        "aspect_ratio": "wide",
        "size": "large",
        "mature": "false",
        "page": str(options.page),
        "page_size": str(OPENVERSE_PAGE_SIZE),
    }
    url = "https://api.openverse.org/v1/images/?" + urllib.parse.urlencode(params)
    return [make_call(url, LONG_TIMEOUT)]


def parse_openverse(options, bodies):
    body = bodies[0]
    entries = []
    for item in body.get("results", []):
        full = item.get("url")
        if not full:
            continue
        entries.append(make_entry(
            str(item.get("id", "")).replace("-", "")[:32],
            item.get("title"),
            openverse_credit(item),
            full,
            openverse_thumb(full, item.get("thumbnail")),
            item.get("width"),
            item.get("height"),
            item.get("filesize"),
            page=item.get("foreign_landing_url"),
            tags=[tag.get("name") for tag in item.get("tags") or [] if isinstance(tag, dict)],
        ))
    return {
        "entries": entries,
        "hasMore": options.page < to_int(body.get("page_count")),
        "seed": "",
    }


# --- cleveland -------------------------------------------------------------

def build_cleveland(options, key):
    params = {
        "q": topic_query("cleveland", options) or "landscape",
        "cc0": "1",
        "has_image": "1",
        "type": "Painting",
        "skip": str((options.page - 1) * PAGE_SIZE),
        "limit": str(PAGE_SIZE),
    }
    url = "https://openaccess-api.clevelandart.org/api/artworks/?" + urllib.parse.urlencode(params)
    return [make_call(url)]


def parse_cleveland(options, bodies):
    body = bodies[0]
    entries = []
    for item in body.get("data", []):
        images = item.get("images") or {}
        print_image = images.get("print") or {}
        web_image = images.get("web") or {}
        source_image = print_image if print_image.get("url") else web_image
        full = source_image.get("url")
        if not full:
            continue
        creators = item.get("creators") or []
        credit = creators[0].get("description") if creators else ""
        entries.append(make_entry(
            item.get("id"),
            item.get("title"),
            credit,
            full,
            web_image.get("url") or full,
            source_image.get("width"),
            source_image.get("height"),
            0,
            page=item.get("url"),
        ))
    skip = (options.page - 1) * PAGE_SIZE
    total = to_int((body.get("info") or {}).get("total"))
    return {"entries": entries, "hasMore": skip + PAGE_SIZE < total, "seed": ""}


# --- bing (feed, all markets merged) ---------------------------------------

BING_MARKETS = (
    "en-US", "en-GB", "ja-JP", "de-DE", "fr-FR", "en-IN",
    "pt-BR", "en-CA", "zh-CN", "it-IT", "es-ES", "en-AU",
)
BING_HOST = "https://www.bing.com"
# Locale suffix such as "_EN-US6907946681" is what differs between markets for one image.
BING_NAME_PATTERN = re.compile(r"id=(.+?)_[A-Za-z]{2}-[A-Za-z]{2}\d+")


def build_bing(options, key):
    if options.page > 1:
        return []
    calls = []
    for market in BING_MARKETS:
        params = {"format": "js", "idx": "0", "n": "8", "mkt": market}
        calls.append(make_call("https://www.bing.com/HPImageArchive.aspx?" + urllib.parse.urlencode(params)))
    return calls


def bing_name(urlbase):
    match = BING_NAME_PATTERN.search(urlbase)
    return match.group(1) if match else urlbase


def bing_page(image):
    if image.get("quiz"):
        return BING_HOST + image["quiz"]
    return image.get("copyrightlink") or ""


def parse_bing(options, bodies):
    seen = set()
    entries = []
    for body in bodies:
        for image in body.get("images", []):
            urlbase = image.get("urlbase")
            if not urlbase:
                continue
            name = bing_name(urlbase)
            if name in seen:
                continue
            seen.add(name)
            entries.append(make_entry(
                name,
                image.get("title"),
                image.get("copyright"),
                BING_HOST + urlbase + "_UHD.jpg",
                BING_HOST + urlbase + "_800x480.jpg",
                3840,
                2160,
                0,
                page=bing_page(image),
            ))
    return {"entries": entries, "hasMore": False, "seed": ""}


# --- spotlight (feed) ------------------------------------------------------

SPOTLIGHT_PAGES = 10
SPOTLIGHT_CALLS_PER_PAGE = 3


def build_spotlight(options, key):
    if options.page > SPOTLIGHT_PAGES:
        return []
    params = {"placement": "88000820", "bcnt": "4", "country": "US", "locale": "en-US", "fmt": "json"}
    url = "https://fd.api.iris.microsoft.com/v4/api/selection?" + urllib.parse.urlencode(params)
    return [make_call(url) for call_index in range(SPOTLIGHT_CALLS_PER_PAGE)]


def loads_spotlight_item(raw):
    if isinstance(raw, str):
        try:
            return json.loads(raw)
        except ValueError:
            return {}
    return raw if isinstance(raw, dict) else {}


def spotlight_page(ad):
    # ctaUri is an Edge deep link ("microsoft-edge:https://www.bing.com/...") that browsers won't open.
    uri = str(ad.get("ctaUri") or "")
    uri = uri[len("microsoft-edge:"):] if uri.startswith("microsoft-edge:") else uri
    return uri if uri.startswith("https://") else ""


def parse_spotlight(options, bodies):
    seen = set()
    entries = []
    for body in bodies:
        for item in (body.get("batchrsp") or {}).get("items", []):
            ad = loads_spotlight_item(item.get("item")).get("ad") or {}
            asset = ((ad.get("landscapeImage") or {}).get("asset")) or ""
            if not asset or asset in seen:
                continue
            seen.add(asset)
            raw_id = hashlib.sha1(asset.encode("utf-8")).hexdigest()[:16]
            entries.append(make_entry(
                raw_id, ad.get("title"), ad.get("copyright"), asset, asset, 3840, 2160, 0,
                page=spotlight_page(ad),
            ))
    return {"entries": entries, "hasMore": options.page < SPOTLIGHT_PAGES, "seed": ""}


# --- picsum (feed) ---------------------------------------------------------

PICSUM_LIMIT = 30


def build_picsum(options, key):
    params = {"page": str(options.page), "limit": str(PICSUM_LIMIT)}
    return [make_call("https://picsum.photos/v2/list?" + urllib.parse.urlencode(params))]


def parse_picsum(options, bodies):
    items = bodies[0]
    entries = []
    for item in items:
        photo_id = str(item.get("id", ""))
        full = item.get("download_url")
        if not photo_id or not full:
            continue
        author = item.get("author") or ""
        entries.append(make_entry(
            photo_id,
            "Photo by " + author,
            author + " / Unsplash",
            full,
            f"https://picsum.photos/id/{photo_id}/640/360",
            item.get("width"),
            item.get("height"),
            0,
            page=item.get("url"),
        ))
    return {"entries": entries, "hasMore": len(items) >= PICSUM_LIMIT, "seed": ""}


# --- unsplash (key) --------------------------------------------------------

def build_unsplash(options, key):
    headers = {"Authorization": "Client-ID " + key}
    query = topic_query("unsplash", options)
    if query:
        order = "latest" if options.sort == "latest" else "relevant"
        params = {
            "query": query,
            "orientation": "landscape",
            "per_page": str(PAGE_SIZE),
            "page": str(options.page),
            "order_by": order,
        }
        url = "https://api.unsplash.com/search/photos?" + urllib.parse.urlencode(params)
    else:
        order = "latest" if options.sort == "latest" else "popular"
        params = {"per_page": str(PAGE_SIZE), "page": str(options.page), "order_by": order}
        url = "https://api.unsplash.com/photos?" + urllib.parse.urlencode(params)
    return [make_call(url, SHORT_TIMEOUT, headers)]


def parse_unsplash(options, bodies):
    body = bodies[0]
    if isinstance(body, dict):
        items = body.get("results", [])
        has_more = options.page < to_int(body.get("total_pages"))
    else:
        items = body
        has_more = len(items) >= PAGE_SIZE
    entries = []
    for item in items:
        urls = item.get("urls") or {}
        raw = urls.get("raw")
        if not raw:
            continue
        separator = "&" if "?" in raw else "?"
        full = raw + separator + "w=3840&q=85&fm=jpg"
        user = item.get("user") or {}
        entries.append(make_entry(
            item.get("id"),
            item.get("description") or item.get("alt_description"),
            (user.get("name") or "") + " / Unsplash",
            full,
            urls.get("small") or raw,
            item.get("width"),
            item.get("height"),
            0,
            page=(item.get("links") or {}).get("html"),
            tags=[tag.get("title") for tag in item.get("tags") or [] if isinstance(tag, dict)],
        ))
    return {"entries": entries, "hasMore": has_more, "seed": ""}


# --- pexels (key) ----------------------------------------------------------

def build_pexels(options, key):
    headers = {"Authorization": key}
    query = topic_query("pexels", options)
    if query:
        params = {
            "query": query,
            "orientation": "landscape",
            "size": "large",
            "per_page": str(PAGE_SIZE),
            "page": str(options.page),
        }
        url = "https://api.pexels.com/v1/search?" + urllib.parse.urlencode(params)
    else:
        params = {"per_page": str(PAGE_SIZE), "page": str(options.page)}
        url = "https://api.pexels.com/v1/curated?" + urllib.parse.urlencode(params)
    return [make_call(url, SHORT_TIMEOUT, headers)]


def parse_pexels(options, bodies):
    body = bodies[0]
    entries = []
    for photo in body.get("photos", []):
        sizes = photo.get("src") or {}
        full = sizes.get("original")
        if not full:
            continue
        entries.append(make_entry(
            photo.get("id"),
            photo.get("alt"),
            (photo.get("photographer") or "") + " / Pexels",
            full,
            sizes.get("medium"),
            photo.get("width"),
            photo.get("height"),
            0,
            page=photo.get("url"),
        ))
    return {"entries": entries, "hasMore": "next_page" in body, "seed": ""}


# --- apod (feed, optional key) ---------------------------------------------

APOD_PAGES = 5
# NASA answers count=24 with HTTP 500 and anonymous Openverse caps page_size at 20 (measured 2026-10-21).
APOD_COUNT = 12


def build_apod(options, key):
    params = {"count": str(APOD_COUNT), "thumbs": "false", "api_key": key or "DEMO_KEY"}
    url = "https://api.nasa.gov/planetary/apod?" + urllib.parse.urlencode(params)
    return [make_call(url, LONG_TIMEOUT)]


def apod_page(date_code):
    # YYYYMMDD -> the archive page name apYYMMDD.html
    return "https://apod.nasa.gov/apod/ap" + date_code[2:] + ".html" if date_code else ""


def parse_apod(options, bodies):
    items = bodies[0]
    if not isinstance(items, list):
        raise ValueError("apod response is not a list")
    entries = []
    for item in items:
        full = item.get("hdurl")
        if item.get("media_type") != "image" or not full:
            continue
        credit = " ".join(str(item.get("copyright") or "").split()) or "NASA"
        date_code = str(item.get("date", "")).replace("-", "")
        entries.append(make_entry(
            date_code,
            item.get("title"),
            credit,
            full,
            item.get("url"),
            0,
            0,
            0,
            page=apod_page(date_code),
        ))
    return {"entries": entries, "hasMore": options.page < APOD_PAGES, "seed": ""}


SOURCES = {
    "wallhaven": Source(build_wallhaven, parse_wallhaven, False, SCREEN_MIN_WIDTH),
    "commons": Source(build_commons, parse_commons, False, SCREEN_MIN_WIDTH),
    "openverse": Source(build_openverse, parse_openverse, False, SCREEN_MIN_WIDTH),
    "cleveland": Source(build_cleveland, parse_cleveland, False, CLEVELAND_MIN_WIDTH),
    "bing": Source(build_bing, parse_bing, True, SCREEN_MIN_WIDTH),
    "spotlight": Source(build_spotlight, parse_spotlight, True, SCREEN_MIN_WIDTH),
    "picsum": Source(build_picsum, parse_picsum, True, SCREEN_MIN_WIDTH),
    "unsplash": Source(build_unsplash, parse_unsplash, False, SCREEN_MIN_WIDTH, "UNSPLASH_ACCESS_KEY", True),
    "pexels": Source(build_pexels, parse_pexels, False, SCREEN_MIN_WIDTH, "PEXELS_API_KEY", True),
    "apod": Source(build_apod, parse_apod, True, SCREEN_MIN_WIDTH, "NASA_API_KEY", False),
}


# --- filtering -------------------------------------------------------------

def passes_fit(entry, fit, min_width):
    if entry["width"] <= 0 or entry["height"] <= 0:
        return True
    if fit == "any":
        return max(entry["width"], entry["height"]) >= ANY_MIN_LONG_EDGE
    ratio = entry["width"] / entry["height"]
    if fit == "landscape":
        return entry["width"] >= min_width and ratio >= LANDSCAPE_MIN_RATIO
    return entry["width"] >= min_width and SCREEN_MIN_RATIO <= ratio <= SCREEN_MAX_RATIO


def matches_query(entry, query):
    haystack = (entry["title"] + " " + entry["credit"]).lower()
    return query.lower() in haystack


def query_filter(spec, options, entries):
    if spec.feed and options.query:
        return [entry for entry in entries if matches_query(entry, options.query)]
    return entries


# --- HTTP ------------------------------------------------------------------

def retry_after_of(headers):
    value = headers.get("Retry-After") if headers is not None else None
    seconds = to_int(value)
    return seconds if seconds > 0 else DEFAULT_RETRY_AFTER


def fetch_call(call):
    """Return (decoded_json_or_None, error_code, retry_after)."""
    request = urllib.request.Request(call.url, headers=call.headers)
    try:
        with urllib.request.urlopen(request, timeout=call.timeout) as response:
            payload = response.read()
    except urllib.error.HTTPError as error:
        if error.code == 429:
            return None, "limited", retry_after_of(error.headers)
        return None, "failed", 0
    except (urllib.error.URLError, OSError):
        return None, "offline", 0
    except http.client.HTTPException:
        return None, "failed", 0
    try:
        return json.loads(payload.decode("utf-8")), "", 0
    except ValueError:
        return None, "failed", 0


def run_calls(calls):
    if not calls:
        return []
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(calls)) as executor:
        return list(executor.map(fetch_call, calls))


def pick_error(outcomes):
    """Return (error_code, retry_after) for a total failure, most actionable first."""
    codes = [(error_code, retry_after) for _body, error_code, retry_after in outcomes]
    for preferred in ("limited", "offline", "failed"):
        for error_code, retry_after in codes:
            if error_code == preferred:
                return error_code, retry_after
    return "failed", 0


def result_object(options, entries=None, has_more=False, seed="", error="", retry_after=0, hidden=0):
    return {
        "source": options.source,
        "page": options.page,
        "hasMore": has_more,
        "seed": seed,
        "error": error,
        "retryAfter": retry_after,
        "hidden": hidden,
        "entries": entries or [],
    }


def search_once(spec, options, key):
    """Fetch and parse one API page before any fit filtering: (parsed, error_code, retry_after)."""
    outcomes = run_calls(spec.build(options, key))
    bodies = [body for body, error_code, _retry in outcomes if not error_code]
    if outcomes and not bodies:
        error_code, retry_after = pick_error(outcomes)
        return None, error_code, retry_after
    try:
        return spec.parse(options, bodies), "", 0
    except (AttributeError, IndexError, KeyError, TypeError, ValueError):
        return None, "failed", 0


def count_hidden_for_any(spec, options, key):
    """How many entries the same page would hold with fit any (the hint for an empty result)."""
    parsed, error_code, _retry = search_once(spec, options._replace(fit="any"), key)
    if error_code:
        return 0
    if "total" in parsed:
        return parsed["total"]
    return len([entry for entry in parsed["entries"] if passes_fit(entry, "any", spec.min_width)])


def run_search(options):
    spec = SOURCES[options.source]
    if unsupported_topic(options):
        return result_object(options, error="unsupported")
    key = ""
    if spec.key_env:
        key = os.environ.get(spec.key_env, "").strip()
        if not key and spec.key_required:
            return result_object(options, error="nokey")

    parsed, error_code, retry_after = search_once(spec, options, key)
    if error_code:
        return result_object(options, error=error_code, retry_after=retry_after)

    fitted = [entry for entry in parsed["entries"] if passes_fit(entry, options.fit, spec.min_width)]
    hidden = len(parsed["entries"]) - len(fitted)
    entries = topic_filter(options, query_filter(spec, options, fitted))
    # Feed sources have no server-side ratio filter to retry against, so only search sources re-ask.
    if not entries and options.fit != "any" and not spec.feed:
        hidden = count_hidden_for_any(spec, options, key)
    return result_object(
        options, entries=entries, has_more=parsed["hasMore"], seed=parsed["seed"], hidden=hidden,
    )


# --- cache -----------------------------------------------------------------

def search_ttl(options):
    """Seconds a search reply may be reused; 0 means never cached."""
    if options.source == "apod":
        return 0  # a random pick on every call
    if options.source == "spotlight":
        return 0 if options.page > 1 else FEED_TTL  # deeper spotlight pages are random too
    if options.source == "bing" and options.page == 1:
        return FEED_TTL
    return SEARCH_TTL


def cache_key(options, key):
    # The key's value never enters the hash: only whether one is configured changes the reply.
    fields = {
        "source": options.source,
        "query": options.query,
        "sort": options.sort,
        "page": options.page,
        "seed": options.seed,
        "fit": options.fit,
        "topics": sorted(options.topics),
        "wallhaven_tag": options.wallhaven_tag,
        "keyed": bool(key),
    }
    text = json.dumps(fields, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def cache_path(name):
    return CACHE_DIR / (name + ".json")


def read_cached(name, ttl, now=None):
    now = time.time() if now is None else now
    try:
        with open(cache_path(name), encoding="utf-8") as handle:
            stored = json.load(handle)
        saved_at = float(stored["savedAt"])
        output = stored["output"]
    except (OSError, ValueError, TypeError, KeyError):
        return None
    if not isinstance(output, dict) or not 0 <= now - saved_at < ttl:
        return None
    return output


def write_cached(name, output, now=None):
    now = time.time() if now is None else now
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(dir=CACHE_DIR, prefix=".tmp-", suffix=".json")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump({"savedAt": now, "output": output}, handle)
            os.replace(tmp_name, cache_path(name))
        except BaseException:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass
            raise
    except (OSError, TypeError, ValueError):
        pass  # a cache that cannot be written must never cost the caller its reply


def prune_age(path):
    """Tag and spelling replies must survive for their whole TTL; search replies go after two days."""
    return SUGGEST_TTL if path.name.startswith(("tags-", "suggest-")) else CACHE_PRUNE_AGE


def prune_cache(now=None):
    """Delete files past their age, but only in directories that have been idle for an hour."""
    now = time.time() if now is None else now
    for directory, pattern in ((CACHE_DIR, "*.json"), (CACHE_DIR / THUMB_DIR_NAME, "*.jpg")):
        try:
            idle = now - directory.stat().st_mtime > CACHE_PRUNE_IDLE
        except OSError:
            continue
        if not idle:
            continue
        for path in directory.glob(pattern):
            try:
                if now - path.stat().st_mtime > prune_age(path):
                    path.unlink()
            except OSError:
                pass


def thumb_path(entry_id):
    return CACHE_DIR / THUMB_DIR_NAME / (entry_id + ".jpg")


def with_cached_thumbs(output):
    """Spotlight has no small thumbnail URL; point at the local JPEG once the prefetch wrote it."""
    if output.get("source") != "spotlight":
        return output
    for entry in output.get("entries", []):
        if entry.get("id") and thumb_path(entry["id"]).is_file():
            entry["thumb"] = thumb_path(entry["id"]).as_uri()
    return output


def thumb_candidates(output):
    if output.get("source") != "spotlight":
        return []
    pending = [
        {"id": entry["id"], "full": entry["full"]}
        for entry in output.get("entries", [])
        if entry.get("id") and not thumb_path(entry["id"]).is_file()
    ]
    return pending[:THUMB_LIMIT]


def start_thumb_prefetch(candidates):
    """Hand the downloads to a detached child so the search command has already returned."""
    if not candidates or not os.path.exists(MAGICK):
        return
    try:
        child = subprocess.Popen(
            [sys.executable, "-I", str(Path(__file__).resolve()), "prefetch-thumbs"],
            stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
            close_fds=True,
        )
        child.stdin.write(json.dumps(candidates).encode("utf-8"))
        child.stdin.close()
    except OSError:
        pass


def fetch_thumb(candidate):
    final = thumb_path(candidate["id"])
    if final.is_file():
        return
    raw = final.with_name(candidate["id"] + ".raw.part")
    out = final.with_name(candidate["id"] + ".part.jpg")
    deadline = time.monotonic() + THUMB_TIMEOUT
    try:
        final.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            ["curl", "-sSfL", "--max-time", str(THUMB_TIMEOUT), "-A", USER_AGENT, "-o", str(raw), candidate["full"]],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            timeout=THUMB_TIMEOUT + 5, check=True,
        )
        subprocess.run(
            [MAGICK, str(raw), "-strip", "-resize", f"{THUMB_WIDTH}x", "-quality", "82", str(out)],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            timeout=max(1.0, deadline - time.monotonic()), check=True,
        )
        os.replace(out, final)
    except (OSError, subprocess.SubprocessError):
        pass
    finally:
        for leftover in (raw, out):
            try:
                leftover.unlink()
            except OSError:
                pass


def run_thumb_child():
    try:
        candidates = json.load(sys.stdin)
    except ValueError:
        return
    if not isinstance(candidates, list):
        return
    safe = [
        item for item in candidates[:THUMB_LIMIT]
        if isinstance(item, dict)
        and re.fullmatch(r"[A-Za-z0-9_-]{1,64}", str(item.get("id", "")))
        and str(item.get("full", "")).startswith("https://")
    ]
    with concurrent.futures.ThreadPoolExecutor(max_workers=THUMB_PARALLEL) as executor:
        list(executor.map(fetch_thumb, safe))


def search_result(options, no_cache=False):
    spec = SOURCES[options.source]
    key = os.environ.get(spec.key_env, "").strip() if spec.key_env else ""
    ttl = search_ttl(options)
    use_cache = ttl > 0 and not no_cache
    name = cache_key(options, key)
    if use_cache:
        cached = read_cached(name, ttl)
        if cached is not None:
            return cached
    output = run_search(options)
    if use_cache and not output["error"]:
        write_cached(name, output)
    return output


# --- suggest (spelling, Wikipedia search) ----------------------------------

def build_suggest(query):
    params = {
        "action": "query",
        "list": "search",
        "srinfo": "suggestion",
        "srlimit": "1",
        "format": "json",
        "srsearch": query,
    }
    return make_call("https://en.wikipedia.org/w/api.php?" + urllib.parse.urlencode(params), SUGGEST_TIMEOUT)


def suggestion_of(query, body):
    try:
        suggestion = body["query"]["searchinfo"]["suggestion"]
    except (KeyError, TypeError):
        return ""
    if not isinstance(suggestion, str):
        return ""
    suggestion = suggestion.strip()
    return "" if suggestion.lower() == query.lower() else suggestion


def suggest_result(query, no_cache=False):
    if not query:
        return {"query": query, "suggestion": ""}
    name = "suggest-" + hashlib.sha256(query.encode("utf-8")).hexdigest()
    if not no_cache:
        cached = read_cached(name, SUGGEST_TTL)
        if cached is not None:
            return cached
    body, error_code, _retry = fetch_call(build_suggest(query))
    if error_code:
        return {"query": query, "suggestion": ""}  # failures are not cached
    output = {"query": query, "suggestion": suggestion_of(query, body)}
    if not no_cache:
        write_cached(name, output)
    return output


# --- tags (one entry's tags, detail lookup) --------------------------------

TAG_TTL = SUGGEST_TTL


def openverse_uuid(entry_id):
    """Openverse entry ids are the image uuid with its dashes removed (see parse_openverse)."""
    text = entry_id.lower()
    if not re.fullmatch(r"[0-9a-f]{32}", text):
        return None
    return "-".join((text[0:8], text[8:12], text[12:16], text[16:20], text[20:32]))


def wallhaven_tag_call(entry_id):
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,64}", entry_id):
        return None
    return make_call("https://wallhaven.cc/api/v1/w/" + entry_id)


def openverse_tag_call(entry_id):
    uuid = openverse_uuid(entry_id)
    if uuid is None:
        return None
    return make_call("https://api.openverse.org/v1/images/" + uuid + "/", LONG_TIMEOUT)


def parse_wallhaven_tags(body):
    tags = (body.get("data") or {}).get("tags") or []
    return [{"name": str(tag["name"]), "wallhavenId": to_int(tag.get("id"))} for tag in tags if tag.get("name")]


def parse_openverse_tags(body):
    return [{"name": str(tag["name"])} for tag in body.get("tags") or [] if tag.get("name")]


TAG_APIS = {
    "wallhaven": (wallhaven_tag_call, parse_wallhaven_tags),
    "openverse": (openverse_tag_call, parse_openverse_tags),
}


def tags_result(source, entry_id, no_cache=False):
    api = TAG_APIS.get(source)
    if api is None or not entry_id:
        return {"tags": []}
    name = "tags-" + hashlib.sha256((source + ":" + entry_id).encode("utf-8")).hexdigest()
    if not no_cache:
        cached = read_cached(name, TAG_TTL)
        if cached is not None:
            return cached
    call = api[0](entry_id)
    if call is None:
        return {"tags": [], "error": "failed"}
    body, error_code, _retry = fetch_call(call)
    if error_code:
        return {"tags": [], "error": error_code}
    try:
        output = {"tags": api[1](body)}
    except (AttributeError, KeyError, TypeError, ValueError):
        return {"tags": [], "error": "failed"}
    if not no_cache:
        write_cached(name, output)
    return output


def positive_int(text):
    try:
        value = int(text)
    except ValueError:
        raise argparse.ArgumentTypeError("page must be an integer")
    if value < 1:
        raise argparse.ArgumentTypeError("page must be >= 1")
    return value


def parse_arguments(argv):
    parser = argparse.ArgumentParser(description="Search online wallpaper sources")
    commands = parser.add_subparsers(dest="command", required=True)
    search_parser = commands.add_parser("search", help="print one JSON search result")
    search_parser.add_argument("--source", required=True, choices=sorted(SOURCES))
    search_parser.add_argument("--query", default="")
    search_parser.add_argument("--sort", default="")
    search_parser.add_argument("--page", type=positive_int, default=1)
    search_parser.add_argument("--seed", default="")
    search_parser.add_argument("--fit", default="screen", choices=FIT_MODES)
    search_parser.add_argument("--topic", action="append", default=[], choices=sorted(TOPICS),
                               help="topic filter, repeatable; all given topics apply together")
    search_parser.add_argument("--wallhaven-tag", default="", help="Wallhaven tag id, exact tag search")
    search_parser.add_argument("--no-cache", action="store_true", help="bypass the reply cache")
    suggest_parser = commands.add_parser("suggest", help="print a spelling suggestion for a query")
    suggest_parser.add_argument("--query", default="")
    suggest_parser.add_argument("--no-cache", action="store_true", help="bypass the reply cache")
    tags_parser = commands.add_parser("tags", help="print the tags of one search entry")
    tags_parser.add_argument("--source", required=True, choices=sorted(SOURCES))
    tags_parser.add_argument("--id", required=True)
    tags_parser.add_argument("--no-cache", action="store_true", help="bypass the reply cache")
    # Internal: downloads spotlight thumbnails for a detached search run; reads a JSON list on stdin.
    commands.add_parser("prefetch-thumbs", help=argparse.SUPPRESS)
    return parser.parse_args(argv)


def emit(output):
    # Flushed before any follow-up work so the shell gets its reply without waiting for it.
    print(json.dumps(output))
    sys.stdout.flush()


def main(argv):
    arguments = parse_arguments(argv)
    if arguments.command == "prefetch-thumbs":
        run_thumb_child()
        return 0
    prune_cache()
    if arguments.command == "suggest":
        query = arguments.query.strip()
        try:
            output = suggest_result(query, arguments.no_cache)
        except Exception:
            output = {"query": query, "suggestion": ""}
        emit(output)
        return 0
    if arguments.command == "tags":
        try:
            output = tags_result(arguments.source, arguments.id.strip(), arguments.no_cache)
        except Exception:
            output = {"tags": [], "error": "failed"}
        emit(output)
        return 0
    tag = arguments.wallhaven_tag.strip()
    options = Options(
        source=arguments.source,
        query=arguments.query.strip(),
        sort=arguments.sort.strip(),
        page=arguments.page,
        seed=arguments.seed.strip(),
        fit=arguments.fit,
        topics=tuple(dict.fromkeys(arguments.topic)),
        wallhaven_tag=tag if tag.isdigit() else "",
    )
    try:
        output = search_result(options, arguments.no_cache)
    except Exception:
        # Contract: always print exactly one JSON object and exit 0, whatever went wrong.
        output = result_object(options, error="failed")
    with_cached_thumbs(output)
    emit(output)
    start_thumb_prefetch(thumb_candidates(output))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
