#!/usr/bin/env python3
"""Offline unit tests for wallpaper-online.py: python3 -I scripts/test_wallpaper_online.py

No network: parsers get canned JSON, and HTTP error mapping is tested with a patched urlopen.
"""

import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import urllib.error
import urllib.parse
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock


SCRIPT = Path(__file__).with_name("wallpaper-online.py")
SPEC = importlib.util.spec_from_file_location("wallpaper_online", SCRIPT)
online = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(online)
REAL_START_PREFETCH = online.start_thumb_prefetch


def options(source="bing", query="", sort="", page=1, seed="", fit="screen", topics=(), wallhaven_tag=""):
    return online.Options(source=source, query=query, sort=sort, page=page, seed=seed, fit=fit,
                          topics=tuple(topics), wallhaven_tag=wallhaven_tag)


class IsolatedTestCase(unittest.TestCase):
    """Each test gets an empty reply cache and never starts a real thumbnail prefetch."""

    def setUp(self):
        self.cache_dir = Path(tempfile.mkdtemp(prefix="wallpaper-online-test-"))
        self.addCleanup(shutil.rmtree, self.cache_dir, True)
        cache_patch = mock.patch.object(online, "CACHE_DIR", self.cache_dir)
        cache_patch.start()
        self.addCleanup(cache_patch.stop)
        prefetch_patch = mock.patch.object(online, "start_thumb_prefetch")
        self.prefetch = prefetch_patch.start()
        self.addCleanup(prefetch_patch.stop)


def wallhaven_item(item_id, width, height):
    return {
        "id": item_id,
        "path": f"https://w.wallhaven.cc/full/{item_id}.jpg",
        "resolution": f"{width}x{height}",
        "url": f"https://wallhaven.cc/w/{item_id}",
    }


def commons_page(page_id, index, width, height):
    return {
        "pageid": page_id, "index": index, "title": f"File:Photo {page_id}.jpg",
        "imageinfo": [{
            "url": f"https://upload.wikimedia.org/a/{page_id}.jpg",
            "thumburl": f"https://upload.wikimedia.org/thumb/a/{page_id}.jpg/640px-{page_id}.jpg",
            "descriptionurl": f"https://commons.wikimedia.org/wiki/File:Photo_{page_id}.jpg",
            "width": width, "height": height, "size": 1, "mime": "image/jpeg",
        }],
    }


def commons_body(pages):
    return {"query": {"pages": {str(page["pageid"]): page for page in pages}}}


def canned_http_error(code, retry_after=None):
    headers = {}
    if retry_after is not None:
        headers["Retry-After"] = retry_after
    return urllib.error.HTTPError("https://example.invalid", code, "x", headers, io.BytesIO(b""))


class CommonHelpers(IsolatedTestCase):
    def test_clean_id_replaces_unsafe_characters_and_caps_length(self):
        self.assertEqual(online.clean_id("OHR.VietnamBridge"), "OHR_VietnamBridge")
        self.assertEqual(len(online.clean_id("a" * 200)), 64)
        self.assertEqual(online.clean_id(""), "item")

    def test_extension_defaults_and_normalizes(self):
        self.assertEqual(online.extension_of("https://x.invalid/a/b.JPEG?x=1"), "jpg")
        self.assertEqual(online.extension_of("https://x.invalid/a/b.png"), "png")
        self.assertEqual(online.extension_of("https://x.invalid/a/b.gif"), "jpg")
        self.assertEqual(online.extension_of("https://images.unsplash.com/photo-1"), "jpg")

    def test_fits_screen_rules(self):
        wide = {"width": 3840, "height": 2160}
        square = {"width": 2000, "height": 2000}
        small = {"width": 1280, "height": 720}
        unknown = {"width": 0, "height": 0}
        self.assertTrue(online.passes_fit(wide, "screen", 1920))
        self.assertFalse(online.passes_fit(square, "screen", 1920))
        self.assertFalse(online.passes_fit(small, "screen", 1920))
        self.assertFalse(online.passes_fit({"width": 1400, "height": 900}, "screen", 1500))
        self.assertTrue(online.passes_fit(unknown, "screen", 1920))

    def test_screen_fit_is_16_by_9_band(self):
        self.assertTrue(online.passes_fit({"width": 2560, "height": 1440}, "screen", 1920))
        self.assertTrue(online.passes_fit({"width": 1920, "height": 1080}, "screen", 1920))
        self.assertTrue(online.passes_fit({"width": 1920, "height": 1200}, "screen", 1920))
        self.assertFalse(online.passes_fit({"width": 1920, "height": 1440}, "screen", 1920))
        self.assertFalse(online.passes_fit({"width": 3440, "height": 1440}, "screen", 1920))
        self.assertFalse(online.passes_fit({"width": 1280, "height": 720}, "screen", 1920))

    def test_4_3_is_landscape_only(self):
        four_three = {"width": 1920, "height": 1440}
        self.assertFalse(online.passes_fit(four_three, "screen", 1920))
        self.assertTrue(online.passes_fit(four_three, "landscape", 1920))
        self.assertTrue(online.passes_fit(four_three, "any", 1920))

    def test_21_9_is_landscape_only(self):
        ultrawide = {"width": 3440, "height": 1440}
        self.assertFalse(online.passes_fit(ultrawide, "screen", 1920))
        self.assertTrue(online.passes_fit(ultrawide, "landscape", 1920))
        self.assertTrue(online.passes_fit(ultrawide, "any", 1920))

    def test_fit_landscape_and_any_rules(self):
        ratio_125 = {"width": 2000, "height": 1600}
        ratio_128 = {"width": 1920, "height": 1500}
        narrow = {"width": 1600, "height": 1200}
        tiny = {"width": 1000, "height": 1000}
        self.assertFalse(online.passes_fit(ratio_125, "screen", 1920))
        self.assertTrue(online.passes_fit(ratio_125, "landscape", 1920))
        self.assertFalse(online.passes_fit(ratio_128, "screen", 1920))
        self.assertTrue(online.passes_fit(ratio_128, "landscape", 1920))
        self.assertFalse(online.passes_fit(narrow, "landscape", 1920))
        self.assertTrue(online.passes_fit(narrow, "any", 1920))
        self.assertFalse(online.passes_fit(tiny, "any", 1920))
        self.assertTrue(online.passes_fit({"width": 0, "height": 0}, "any", 1920))

    def test_feed_query_filter_is_case_insensitive_substring(self):
        spec = online.SOURCES["bing"]
        entries = [
            online.make_entry("a", "Vietnam Bridge", "© Getty Images", "https://x.invalid/a.jpg", "", 3840, 2160, 0),
            online.make_entry("b", "Alpine Lake", "© Someone", "https://x.invalid/b.jpg", "", 3840, 2160, 0),
        ]
        kept = online.query_filter(spec, options(query="BRIDGE"), entries)
        self.assertEqual([entry["id"] for entry in kept], ["a"])
        kept = online.query_filter(spec, options(query="getty"), entries)
        self.assertEqual([entry["id"] for entry in kept], ["a"])

    def test_search_sources_do_not_query_filter(self):
        spec = online.SOURCES["wallhaven"]
        entries = [online.make_entry("a", "Vietnam", "", "https://x.invalid/a.jpg", "", 3840, 2160, 0)]
        self.assertEqual(len(online.query_filter(spec, options(source="wallhaven", query="zzz"), entries)), 1)

    def test_retry_after_defaults_to_sixty(self):
        self.assertEqual(online.retry_after_of({"Retry-After": "30"}), 30)
        self.assertEqual(online.retry_after_of({"Retry-After": "Wed, 21 Oct"}), 60)
        self.assertEqual(online.retry_after_of({}), 60)


class WallhavenTests(IsolatedTestCase):
    def test_query_uses_relevance_and_encodes_spaces(self):
        call = online.build_wallhaven(options(source="wallhaven", query="mountain lake", sort="random"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["q"], ["mountain lake"])
        self.assertEqual(query["sorting"], ["relevance"])
        self.assertNotIn("topRange", query)
        self.assertIn("atleast", query)

    def test_default_toplist_has_range_and_random_passes_seed(self):
        call = online.build_wallhaven(options(source="wallhaven"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["sorting"], ["toplist"])
        self.assertEqual(query["topRange"], ["1M"])
        call = online.build_wallhaven(options(source="wallhaven", sort="random", seed="abc"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["seed"], ["abc"])

    def test_parse_normalizes_and_reports_paging(self):
        body = {
            "data": [
                {"id": "94x38z", "path": "https://w.wallhaven.cc/full/94/wallhaven-94x38z.png",
                 "thumbs": {"large": "https://th.wallhaven.cc/lg/94/94x38z.jpg"},
                 "resolution": "2560x1440", "file_size": 123456},
                {"id": "nopath"},
            ],
            "meta": {"current_page": 1, "last_page": 4, "seed": "s3ed"},
        }
        parsed = online.parse_wallhaven(options(source="wallhaven"), [body])
        self.assertEqual(len(parsed["entries"]), 1)
        entry = parsed["entries"][0]
        self.assertEqual(entry["id"], "94x38z")
        self.assertEqual((entry["width"], entry["height"]), (2560, 1440))
        self.assertEqual(entry["ext"], "png")
        self.assertEqual(entry["size"], 123456)
        self.assertTrue(parsed["hasMore"])
        self.assertEqual(parsed["seed"], "s3ed")


class CommonsTests(IsolatedTestCase):
    def test_query_builds_filtered_search_without_random(self):
        call = online.build_commons(options(source="commons", query="mountain lake"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["gsrsearch"], ["mountain lake filetype:bitmap filew:>1919"])
        self.assertNotIn("gsrsort", query)
        self.assertEqual(query["gsroffset"], ["0"])

    def test_feed_build_uses_featured_and_random(self):
        call = online.build_commons(options(source="commons", page=3), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertIn("incategory:Featured_pictures_on_Wikimedia_Commons", query["gsrsearch"][0])
        self.assertEqual(query["gsrsort"], ["random"])
        self.assertEqual(query["gsroffset"], ["48"])

    def test_parse_orders_by_index_filters_mime_and_builds_full(self):
        body = {
            "continue": {"gsroffset": 24, "continue": "gsoffset||"},
            "query": {"pages": {
                "11": {
                    "pageid": 11, "index": 2, "title": "File:Big.one.jpg",
                    "imageinfo": [{
                        "url": "https://upload.wikimedia.org/a/Big.one.jpg",
                        "thumburl": "https://upload.wikimedia.org/thumb/a/Big.one.jpg/640px-Big.one.jpg",
                        "width": 8358, "height": 1972, "size": 999, "mime": "image/jpeg",
                    }],
                },
                "22": {
                    "pageid": 22, "index": 1, "title": "File:Gif.gif",
                    "imageinfo": [{"url": "https://u/g.gif", "thumburl": "https://u/640px-g.gif",
                                   "width": 800, "height": 600, "mime": "image/gif"}],
                },
                "33": {
                    "pageid": 33, "index": 0, "title": "File:Small.png",
                    "imageinfo": [{"url": "https://u/Small.png", "thumburl": "https://u/640px-Small.png",
                                   "width": 3000, "height": 2000, "size": 5, "mime": "image/png"}],
                },
            }},
        }
        parsed = online.parse_commons(options(source="commons"), [body])
        ids = [entry["id"] for entry in parsed["entries"]]
        self.assertEqual(ids, ["33", "11"])
        self.assertEqual(parsed["entries"][0]["full"], "https://u/Small.png")
        self.assertEqual(parsed["entries"][0]["title"], "Small")
        self.assertEqual(parsed["entries"][1]["title"], "Big.one")
        self.assertEqual(parsed["entries"][1]["full"],
                         "https://upload.wikimedia.org/thumb/a/Big.one.jpg/3840px-Big.one.jpg")
        self.assertTrue(parsed["hasMore"])

    def test_no_continue_means_no_more(self):
        parsed = online.parse_commons(options(source="commons"), [{"batchcomplete": ""}])
        self.assertEqual(parsed["entries"], [])
        self.assertFalse(parsed["hasMore"])


class OpenverseTests(IsolatedTestCase):
    def test_parse_builds_credit_and_id(self):
        body = {
            "page_count": 3,
            "results": [{
                "id": "4e9974ae-da9a-4af0-8f98-d3c2304a5280",
                "url": "https://upload.example/x.jpg", "thumbnail": "https://api.example/thumb/",
                "width": 6613, "height": 3720, "filesize": 7652409, "filetype": "jpg",
                "license": "by-sa", "license_version": "4.0", "creator": "Basile Morin",
            }],
        }
        parsed = online.parse_openverse(options(source="openverse", page=1), [body])
        entry = parsed["entries"][0]
        self.assertEqual(entry["id"], "4e9974aeda9a4af08f98d3c2304a5280")
        self.assertEqual(len(entry["id"]), 32)
        self.assertEqual(entry["credit"], "Basile Morin · BY-SA 4.0")
        self.assertEqual(entry["thumb"], "https://api.example/thumb/")
        self.assertEqual(entry["size"], 7652409)
        self.assertTrue(parsed["hasMore"])
        self.assertFalse(online.parse_openverse(options(source="openverse", page=3), [body])["hasMore"])

    def test_commons_hosted_images_use_special_filepath_thumb(self):
        thumb = online.openverse_thumb(
            "https://upload.wikimedia.org/wikipedia/commons/e/e1/Sea%20wall_%C3%A9.jpg",
            "https://api.openverse.org/v1/images/x/thumb/",
        )
        self.assertEqual(
            thumb,
            "https://commons.wikimedia.org/wiki/Special:FilePath/Sea%20wall_%C3%A9.jpg?width=640",
        )
        self.assertEqual(
            online.openverse_thumb("https://flickr.example/a.jpg", "https://api.openverse.org/t/"),
            "https://api.openverse.org/t/",
        )

    def test_default_query_is_landscape_and_timeout_is_long(self):
        call = online.build_openverse(options(source="openverse"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["q"], ["landscape"])
        self.assertEqual(call.timeout, 25)


class ClevelandTests(IsolatedTestCase):
    def test_parse_prefers_print_converts_strings_and_credits(self):
        body = {
            "info": {"total": 3000},
            "data": [{
                "id": 147016, "title": "Virgin and Child in a Landscape",
                "images": {
                    "web": {"url": "https://c/web.jpg", "width": "778", "height": "893"},
                    "print": {"url": "https://c/print.jpg", "width": "1536", "height": "1931"},
                },
                "creators": [{"description": "Jan Gossaert (Flemish)"}],
            }, {
                "id": 2, "title": "Web only",
                "images": {"web": {"url": "https://c/only.jpg", "width": "1600", "height": "1000"}},
                "creators": [],
            }],
        }
        parsed = online.parse_cleveland(options(source="cleveland", page=1), [body])
        first, second = parsed["entries"]
        self.assertEqual(first["full"], "https://c/print.jpg")
        self.assertEqual(first["thumb"], "https://c/web.jpg")
        self.assertEqual((first["width"], first["height"]), (1536, 1931))
        self.assertEqual(first["credit"], "Jan Gossaert (Flemish)")
        self.assertEqual(second["full"], "https://c/only.jpg")
        self.assertEqual(second["credit"], "")
        self.assertTrue(parsed["hasMore"])

    def test_skip_and_total_decide_has_more(self):
        body = {"info": {"total": 40}, "data": []}
        self.assertTrue(online.parse_cleveland(options(source="cleveland", page=1), [body])["hasMore"])
        self.assertFalse(online.parse_cleveland(options(source="cleveland", page=2), [body])["hasMore"])

    def test_cleveland_min_width_is_1500(self):
        self.assertEqual(online.SOURCES["cleveland"].min_width, 1500)
        small = online.make_entry("x", "", "", "https://c/a.jpg", "", 1400, 1000, 0)
        self.assertFalse(online.passes_fit(small, "screen", online.SOURCES["cleveland"].min_width))


class BingTests(IsolatedTestCase):
    def test_builds_one_call_per_market_on_page_one_only(self):
        calls = online.build_bing(options(source="bing"), "")
        self.assertEqual(len(calls), 12)
        self.assertEqual(online.build_bing(options(source="bing", page=2), ""), [])

    def test_parse_dedupes_across_markets_and_builds_urls(self):
        first = {"images": [
            {"urlbase": "/th?id=OHR.VietnamBridge_EN-US6907946681", "title": "Winging it", "copyright": "© A"},
            {"urlbase": "/th?id=OHR.Alps_EN-US1111111111", "title": "Alps", "copyright": "© B"},
        ]}
        second = {"images": [
            {"urlbase": "/th?id=OHR.VietnamBridge_DE-DE2222222222", "title": "Brücke", "copyright": "© A"},
        ]}
        parsed = online.parse_bing(options(source="bing"), [first, second])
        self.assertEqual([entry["id"] for entry in parsed["entries"]], ["OHR_VietnamBridge", "OHR_Alps"])
        entry = parsed["entries"][0]
        self.assertEqual(entry["title"], "Winging it")
        self.assertEqual(entry["full"], "https://www.bing.com/th?id=OHR.VietnamBridge_EN-US6907946681_UHD.jpg")
        self.assertEqual(entry["thumb"], "https://www.bing.com/th?id=OHR.VietnamBridge_EN-US6907946681_800x480.jpg")
        self.assertEqual((entry["width"], entry["height"]), (3840, 2160))
        self.assertEqual(entry["ext"], "jpg")
        self.assertFalse(parsed["hasMore"])


class SpotlightTests(IsolatedTestCase):
    def test_parses_item_string_and_dedupes(self):
        ad = {"ad": {
            "landscapeImage": {"asset": "https://img.example/land.jpg"},
            "title": "Glacier", "copyright": "© Ice",
        }}
        body = {"batchrsp": {"items": [
            {"item": json.dumps(ad)},
            {"item": json.dumps(ad)},
            {"item": "not json"},
            {"item": json.dumps({"ad": {}})},
        ]}}
        parsed = online.parse_spotlight(options(source="spotlight"), [body, body])
        self.assertEqual(len(parsed["entries"]), 1)
        entry = parsed["entries"][0]
        self.assertEqual(len(entry["id"]), 16)
        self.assertEqual(entry["full"], entry["thumb"])
        self.assertEqual(entry["title"], "Glacier")
        self.assertEqual(entry["credit"], "© Ice")
        self.assertEqual((entry["width"], entry["height"]), (3840, 2160))
        self.assertTrue(parsed["hasMore"])

    def test_three_calls_per_page_and_end_after_page_ten(self):
        self.assertEqual(len(online.build_spotlight(options(source="spotlight"), "")), 3)
        self.assertEqual(online.build_spotlight(options(source="spotlight", page=11), ""), [])
        parsed = online.parse_spotlight(options(source="spotlight", page=10), [{"batchrsp": {"items": []}}])
        self.assertFalse(parsed["hasMore"])


class PicsumTests(IsolatedTestCase):
    def test_parse_builds_thumb_and_title(self):
        items = [{"id": str(index), "author": "Ann", "width": 5000, "height": 3333,
                  "download_url": f"https://picsum.photos/id/{index}/5000/3333"} for index in range(30)]
        parsed = online.parse_picsum(options(source="picsum"), [items])
        entry = parsed["entries"][0]
        self.assertEqual(entry["thumb"], "https://picsum.photos/id/0/640/360")
        self.assertEqual(entry["full"], "https://picsum.photos/id/0/5000/3333")
        self.assertEqual(entry["title"], "Photo by Ann")
        self.assertEqual(entry["credit"], "Ann / Unsplash")
        self.assertTrue(parsed["hasMore"])
        self.assertFalse(online.parse_picsum(options(source="picsum"), [items[:5]])["hasMore"])


class KeyedSourceTests(IsolatedTestCase):
    def setUp(self):
        super().setUp()
        self.saved_environ = dict(os.environ)

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.saved_environ)
        super().tearDown()

    def test_missing_keys_return_nokey_without_any_request(self):
        os.environ.pop("UNSPLASH_ACCESS_KEY", None)
        os.environ.pop("PEXELS_API_KEY", None)
        with mock.patch.object(online.urllib.request, "urlopen", side_effect=AssertionError("no request")):
            self.assertEqual(online.run_search(options(source="unsplash"))["error"], "nokey")
            self.assertEqual(online.run_search(options(source="pexels"))["error"], "nokey")

    def test_unsplash_search_and_feed_urls_and_headers(self):
        os.environ["UNSPLASH_ACCESS_KEY"] = "secret-key"
        search = online.build_unsplash(options(source="unsplash", query="forest path", sort="latest"), "secret-key")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(search.url).query)
        self.assertEqual(query["query"], ["forest path"])
        self.assertEqual(query["order_by"], ["latest"])
        self.assertEqual(search.headers["Authorization"], "Client-ID secret-key")
        feed = online.build_unsplash(options(source="unsplash"), "secret-key")[0]
        self.assertIn("order_by=popular", feed.url)
        self.assertIn("/photos?", feed.url)

    def test_unsplash_parse_search_and_feed_shapes(self):
        photo = {
            "id": "abc", "width": 4000, "height": 2667, "description": None,
            "alt_description": "a forest", "user": {"name": "Jo"},
            "urls": {"raw": "https://images.unsplash.com/photo-1?ixid=x", "small": "https://images.unsplash.com/s"},
        }
        search_body = {"total_pages": 2, "results": [photo]}
        parsed = online.parse_unsplash(options(source="unsplash", query="forest", page=1), [search_body])
        entry = parsed["entries"][0]
        self.assertEqual(entry["full"], "https://images.unsplash.com/photo-1?ixid=x&w=3840&q=85&fm=jpg")
        self.assertEqual(entry["title"], "a forest")
        self.assertEqual(entry["credit"], "Jo / Unsplash")
        self.assertTrue(parsed["hasMore"])
        feed = online.parse_unsplash(options(source="unsplash"), [[photo]])
        self.assertFalse(feed["hasMore"])

    def test_pexels_parse_and_next_page(self):
        body = {
            "next_page": "https://api.pexels.com/v1/curated?page=2",
            "photos": [{"id": 9, "width": 6000, "height": 4000, "alt": "Lake", "photographer": "Sam",
                        "src": {"original": "https://images.pexels.com/photos/9/a.jpeg", "medium": "https://m/9.jpg"}}],
        }
        parsed = online.parse_pexels(options(source="pexels"), [body])
        entry = parsed["entries"][0]
        self.assertEqual(entry["full"], "https://images.pexels.com/photos/9/a.jpeg")
        self.assertEqual(entry["thumb"], "https://m/9.jpg")
        self.assertEqual(entry["credit"], "Sam / Pexels")
        self.assertEqual(entry["ext"], "jpg")
        self.assertTrue(parsed["hasMore"])

    def test_pexels_auth_header_is_raw_key(self):
        os.environ["PEXELS_API_KEY"] = "pk"
        call = online.build_pexels(options(source="pexels"), "pk")[0]
        self.assertEqual(call.headers["Authorization"], "pk")
        self.assertIn("/v1/curated?", call.url)

    def test_apod_filters_media_and_normalizes_credit(self):
        items = [
            {"date": "2026-10-20", "media_type": "image", "title": "Nebula", "url": "https://a/n.jpg",
             "hdurl": "https://a/hd/n.jpg", "copyright": "  Jane\n   Doe "},
            {"date": "2026-10-19", "media_type": "video", "title": "Clip", "url": "https://v"},
            {"date": "2026-10-18", "media_type": "image", "title": "No copyright", "url": "https://a/x.jpg",
             "hdurl": "https://a/hd/x.png"},
        ]
        parsed = online.parse_apod(options(source="apod", page=1), [items])
        self.assertEqual([entry["id"] for entry in parsed["entries"]], ["20261020", "20261018"])
        self.assertEqual(parsed["entries"][0]["credit"], "Jane Doe")
        self.assertEqual(parsed["entries"][1]["credit"], "NASA")
        self.assertEqual(parsed["entries"][1]["ext"], "png")
        self.assertTrue(parsed["hasMore"])
        self.assertFalse(online.parse_apod(options(source="apod", page=5), [items])["hasMore"])

    def test_apod_non_list_body_is_a_failure(self):
        with self.assertRaises(ValueError):
            online.parse_apod(options(source="apod"), [{"error": {"code": "OVER_RATE_LIMIT"}}])

    def test_apod_uses_nasa_key_env_or_demo_key_without_printing_it(self):
        os.environ["NASA_API_KEY"] = "nasa-secret"
        call = online.build_apod(options(source="apod"), "nasa-secret")[0]
        self.assertIn("api_key=nasa-secret", call.url)
        self.assertEqual(call.timeout, 25)
        call = online.build_apod(options(source="apod"), "")[0]
        self.assertIn("api_key=DEMO_KEY", call.url)


class FetchAndRunTests(IsolatedTestCase):
    def fake_response(self, payload):
        response = mock.MagicMock()
        response.__enter__.return_value.read.return_value = payload
        response.__exit__.return_value = False
        return response

    def test_429_maps_to_limited_with_retry_after(self):
        error = canned_http_error(429, retry_after="45")
        with mock.patch.object(online.urllib.request, "urlopen", side_effect=error):
            outcome = online.fetch_call(online.make_call("https://x.invalid/"))
        self.assertEqual(outcome, (None, "limited", 45))

    def test_other_http_error_is_failed(self):
        with mock.patch.object(online.urllib.request, "urlopen", side_effect=canned_http_error(500)):
            self.assertEqual(online.fetch_call(online.make_call("https://x.invalid/"))[1], "failed")

    def test_connection_errors_are_offline(self):
        for raised in (urllib.error.URLError("refused"), TimeoutError("timed out"), ConnectionResetError()):
            with mock.patch.object(online.urllib.request, "urlopen", side_effect=raised):
                self.assertEqual(online.fetch_call(online.make_call("https://x.invalid/"))[1], "offline")

    def test_bad_json_is_failed(self):
        with mock.patch.object(online.urllib.request, "urlopen", return_value=self.fake_response(b"<html>")):
            self.assertEqual(online.fetch_call(online.make_call("https://x.invalid/"))[1], "failed")

    def test_user_agent_is_sent(self):
        with mock.patch.object(online.urllib.request, "urlopen", return_value=self.fake_response(b"{}")) as opener:
            online.fetch_call(online.make_call("https://x.invalid/"))
        request = opener.call_args[0][0]
        self.assertEqual(request.get_header("User-agent"), online.USER_AGENT)

    def test_bing_partial_failure_still_returns_entries(self):
        good = {"images": [{"urlbase": "/th?id=OHR.Ok_EN-US1", "title": "Ok", "copyright": "c"}]}
        outcomes = [(good, "", 0), (None, "offline", 0), (None, "failed", 0)]
        with mock.patch.object(online, "run_calls", return_value=outcomes):
            result = online.run_search(options(source="bing"))
        self.assertEqual(result["error"], "")
        self.assertEqual([entry["id"] for entry in result["entries"]], ["OHR_Ok"])

    def test_all_failed_reports_most_actionable_error(self):
        outcomes = [(None, "offline", 0), (None, "limited", 90), (None, "failed", 0)]
        with mock.patch.object(online, "run_calls", return_value=outcomes):
            result = online.run_search(options(source="bing"))
        self.assertEqual(result["error"], "limited")
        self.assertEqual(result["retryAfter"], 90)
        self.assertEqual(result["entries"], [])
        self.assertFalse(result["hasMore"])

    def test_single_source_offline_result_shape(self):
        with mock.patch.object(online.urllib.request, "urlopen", side_effect=urllib.error.URLError("down")):
            result = online.run_search(options(source="wallhaven"))
        self.assertEqual(result["error"], "offline")
        self.assertEqual(set(result), {"source", "page", "hasMore", "seed", "error", "retryAfter", "hidden", "entries"})

    def test_main_prints_one_json_object_and_exits_zero_on_errors(self):
        buffer = io.StringIO()
        with mock.patch.object(online.urllib.request, "urlopen", side_effect=canned_http_error(502)):
            with redirect_stdout(buffer):
                code = online.main(["search", "--source", "wallhaven", "--query", "mountain lake"])
        self.assertEqual(code, 0)
        output = json.loads(buffer.getvalue())
        self.assertEqual(output["error"], "failed")
        self.assertEqual(output["source"], "wallhaven")

    def test_unknown_source_and_bad_page_are_argument_errors(self):
        with redirect_stdout(io.StringIO()):
            with self.assertRaises(SystemExit) as unknown:
                online.parse_arguments(["search", "--source", "nope"])
            with self.assertRaises(SystemExit) as bad_page:
                online.parse_arguments(["search", "--source", "bing", "--page", "0"])
        self.assertEqual(unknown.exception.code, 2)
        self.assertEqual(bad_page.exception.code, 2)


class FitTests(IsolatedTestCase):
    def test_wallhaven_maps_each_fit_to_api_params(self):
        expected = {
            "screen": {"atleast": ["1920x1080"], "ratios": ["16x9"]},
            "landscape": {"atleast": ["1920x1080"], "ratios": ["landscape"]},
            "any": {"atleast": ["1280x720"]},
        }
        for fit, params in expected.items():
            with self.subTest(fit=fit):
                call = online.build_wallhaven(options(source="wallhaven", fit=fit), "")[0]
                query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
                for name, values in params.items():
                    self.assertEqual(query[name], values)
                if fit == "any":
                    self.assertNotIn("ratios", query)

    def test_wallhaven_reply_per_fit_with_hidden_count(self):
        body = {
            "data": [
                wallhaven_item("a", 3840, 2160),
                wallhaven_item("b", 2560, 1080),
                wallhaven_item("c", 1600, 1200),
                wallhaven_item("d", 1000, 1000),
                wallhaven_item("e", 1920, 1500),
                wallhaven_item("f", 0, 0),
            ],
            "meta": {"current_page": 1, "last_page": 1, "total": 6},
        }
        expected = {
            "screen": (["a", "f"], 4),
            "landscape": (["a", "b", "e", "f"], 2),
            "any": (["a", "b", "c", "e", "f"], 1),
        }
        for fit, (ids, hidden) in expected.items():
            with self.subTest(fit=fit), mock.patch.object(online, "run_calls", return_value=[(body, "", 0)]):
                result = online.run_search(options(source="wallhaven", fit=fit))
                self.assertEqual([entry["id"] for entry in result["entries"]], ids)
                self.assertEqual(result["hidden"], hidden)

    def test_commons_reply_per_fit_with_hidden_count(self):
        body = commons_body([
            commons_page(1, 0, 3000, 2000),
            commons_page(2, 1, 1400, 1000),
            commons_page(3, 2, 1000, 1000),
            commons_page(4, 3, 1920, 1500),
            commons_page(5, 4, 2560, 1440),
        ])
        expected = {
            "screen": (["5"], 4),
            "landscape": (["1", "4", "5"], 2),
            "any": (["1", "2", "4", "5"], 1),
        }
        for fit, (ids, hidden) in expected.items():
            with self.subTest(fit=fit), mock.patch.object(online, "run_calls", return_value=[(body, "", 0)]):
                result = online.run_search(options(source="commons", fit=fit))
                self.assertEqual([entry["id"] for entry in result["entries"]], ids)
                self.assertEqual(result["hidden"], hidden)

    def test_empty_screen_page_asks_any_once_and_reports_wallhaven_total(self):
        empty = {"data": [], "meta": {"current_page": 1, "last_page": 1, "total": 0}}
        any_reply = {
            "data": [wallhaven_item("c", 1600, 1200), wallhaven_item("e", 1920, 1500)],
            "meta": {"current_page": 1, "last_page": 1, "total": 7},
        }
        with mock.patch.object(online, "run_calls", side_effect=[[(empty, "", 0)], [(any_reply, "", 0)]]) as run:
            result = online.run_search(options(source="wallhaven", query="draco malfoy"))
        self.assertEqual(result["entries"], [])
        self.assertEqual(result["error"], "")
        self.assertEqual(result["hidden"], 7)
        self.assertEqual(run.call_count, 2)
        fallback_url = run.call_args_list[1][0][0][0].url
        self.assertIn("atleast=1280x720", fallback_url)
        self.assertNotIn("ratios", fallback_url)

    def test_empty_commons_page_counts_entries_the_any_fit_keeps(self):
        body = commons_body([
            commons_page(2, 0, 1400, 1000),
            commons_page(3, 1, 1000, 1000),
            commons_page(5, 2, 1300, 1000),
        ])
        with mock.patch.object(online, "run_calls", return_value=[(body, "", 0)]) as run:
            result = online.run_search(options(source="commons", query="pond"))
        self.assertEqual(result["entries"], [])
        self.assertEqual(result["hidden"], 2)
        self.assertEqual(run.call_count, 2)

    def test_any_fit_empty_page_makes_no_extra_request(self):
        empty = {"data": [], "meta": {"current_page": 1, "last_page": 1, "total": 0}}
        with mock.patch.object(online, "run_calls", return_value=[(empty, "", 0)]) as run:
            result = online.run_search(options(source="wallhaven", fit="any"))
        self.assertEqual(run.call_count, 1)
        self.assertEqual(result["hidden"], 0)

    def test_feed_source_counts_drops_without_second_request(self):
        items = [
            {"id": str(index), "author": "A", "width": 1000, "height": 1000,
             "download_url": f"https://picsum.photos/id/{index}/1000/1000"}
            for index in range(3)
        ]
        with mock.patch.object(online, "run_calls", return_value=[(items, "", 0)]) as run:
            result = online.run_search(options(source="picsum"))
        self.assertEqual(result["entries"], [])
        self.assertEqual(result["hidden"], 3)
        self.assertEqual(run.call_count, 1)

    def test_search_fit_argument_defaults_to_screen_and_rejects_unknown(self):
        self.assertEqual(online.parse_arguments(["search", "--source", "wallhaven"]).fit, "screen")
        self.assertEqual(online.parse_arguments(["search", "--source", "wallhaven", "--fit", "any"]).fit, "any")
        with redirect_stdout(io.StringIO()):
            with self.assertRaises(SystemExit) as bad_fit:
                online.parse_arguments(["search", "--source", "wallhaven", "--fit", "square"])
        self.assertEqual(bad_fit.exception.code, 2)


class PageFieldTests(IsolatedTestCase):
    def test_wallhaven_page_is_item_url(self):
        body = {"data": [wallhaven_item("94x38z", 3840, 2160)], "meta": {}}
        entry = online.parse_wallhaven(options(source="wallhaven"), [body])["entries"][0]
        self.assertEqual(entry["page"], "https://wallhaven.cc/w/94x38z")

    def test_commons_page_is_description_url(self):
        body = commons_body([commons_page(7, 0, 3000, 2000)])
        entry = online.parse_commons(options(source="commons"), [body])["entries"][0]
        self.assertEqual(entry["page"], "https://commons.wikimedia.org/wiki/File:Photo_7.jpg")

    def test_openverse_page_is_foreign_landing_url(self):
        body = {"page_count": 1, "results": [{
            "id": "x1", "url": "https://upload.example/x.jpg", "width": 3000, "height": 2000,
            "foreign_landing_url": "https://www.flickr.com/photos/1/",
        }]}
        entry = online.parse_openverse(options(source="openverse"), [body])["entries"][0]
        self.assertEqual(entry["page"], "https://www.flickr.com/photos/1/")

    def test_cleveland_page_is_item_url(self):
        body = {"info": {"total": 1}, "data": [{
            "id": 1, "title": "T", "url": "https://www.clevelandart.org/art/1",
            "images": {"web": {"url": "https://c/w.jpg", "width": "800", "height": "600"}},
        }]}
        entry = online.parse_cleveland(options(source="cleveland"), [body])["entries"][0]
        self.assertEqual(entry["page"], "https://www.clevelandart.org/art/1")

    def test_bing_page_prefers_quiz_then_copyrightlink_then_empty(self):
        body = {"images": [
            {"urlbase": "/th?id=OHR.A_EN-US1", "quiz": "/search?q=a"},
            {"urlbase": "/th?id=OHR.B_EN-US2", "copyrightlink": "https://www.bing.com/c"},
            {"urlbase": "/th?id=OHR.C_EN-US3"},
        ]}
        entries = online.parse_bing(options(source="bing"), [body])["entries"]
        self.assertEqual([entry["page"] for entry in entries], [
            "https://www.bing.com/search?q=a", "https://www.bing.com/c", "",
        ])

    def test_spotlight_page_is_cta_uri(self):
        ad = {"ad": {"landscapeImage": {"asset": "https://img.example/x.jpg"},
                     "ctaUri": "microsoft-edge:https://www.bing.com/spotlight?spotlightid=DS_X"}}
        body = {"batchrsp": {"items": [{"item": json.dumps(ad)}]}}
        entry = online.parse_spotlight(options(source="spotlight"), [body])["entries"][0]
        self.assertEqual(entry["page"], "https://www.bing.com/spotlight?spotlightid=DS_X")
        self.assertEqual(online.spotlight_page({"ctaUri": "ms-windows-store://x"}), "")

    def test_picsum_page_is_unsplash_url(self):
        items = [{"id": "5", "author": "Ann", "width": 5000, "height": 3333,
                  "download_url": "https://picsum.photos/id/5/5000/3333",
                  "url": "https://unsplash.com/photos/abc"}]
        entry = online.parse_picsum(options(source="picsum"), [items])["entries"][0]
        self.assertEqual(entry["page"], "https://unsplash.com/photos/abc")

    def test_unsplash_page_is_links_html(self):
        photo = {"id": "abc", "width": 4000, "height": 2667,
                 "urls": {"raw": "https://images.unsplash.com/photo-1"},
                 "links": {"html": "https://unsplash.com/photos/abc"}}
        entry = online.parse_unsplash(options(source="unsplash"), [[photo]])["entries"][0]
        self.assertEqual(entry["page"], "https://unsplash.com/photos/abc")

    def test_pexels_page_is_url(self):
        body = {"photos": [{"id": 9, "width": 6000, "height": 4000, "url": "https://www.pexels.com/photo/9/",
                            "src": {"original": "https://images.pexels.com/photos/9/a.jpeg"}}]}
        entry = online.parse_pexels(options(source="pexels"), [body])["entries"][0]
        self.assertEqual(entry["page"], "https://www.pexels.com/photo/9/")

    def test_apod_page_is_archive_page_for_date(self):
        items = [{"date": "2026-10-20", "media_type": "image", "title": "Nebula",
                  "url": "https://a/n.jpg", "hdurl": "https://a/hd/n.jpg"}]
        entry = online.parse_apod(options(source="apod"), [items])["entries"][0]
        self.assertEqual(entry["page"], "https://apod.nasa.gov/apod/ap261020.html")

    def test_missing_page_is_empty_string(self):
        entry = online.make_entry("a", "", "", "https://x.invalid/a.jpg", "", 0, 0, 0)
        self.assertEqual(entry["page"], "")


class SuggestTests(IsolatedTestCase):
    def test_request_carries_query_timeout_and_user_agent(self):
        call = online.build_suggest("dracco malfoy")
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertTrue(call.url.startswith("https://en.wikipedia.org/w/api.php?"))
        self.assertEqual(query["srsearch"], ["dracco malfoy"])
        self.assertEqual(query["srinfo"], ["suggestion"])
        self.assertEqual(query["list"], ["search"])
        self.assertEqual(call.timeout, 8)
        self.assertEqual(call.headers["User-Agent"], online.USER_AGENT)

    def test_parses_suggestion_and_drops_same_or_missing(self):
        body = {"query": {"searchinfo": {"suggestion": "malfoy"}, "search": []}}
        self.assertEqual(online.suggestion_of("malfoid", body), "malfoy")
        same = {"query": {"searchinfo": {"suggestion": "draco malfoy"}}}
        self.assertEqual(online.suggestion_of("Draco Malfoy", same), "")
        self.assertEqual(online.suggestion_of("x", {"query": {"search": []}}), "")
        self.assertEqual(online.suggestion_of("x", ["not", "a", "dict"]), "")
        self.assertEqual(online.suggestion_of("x", {"query": {"searchinfo": {"suggestion": None}}}), "")

    def test_errors_and_empty_query_give_empty_suggestion(self):
        with mock.patch.object(online, "fetch_call", return_value=(None, "offline", 0)):
            self.assertEqual(online.suggest_result("malfoid"), {"query": "malfoid", "suggestion": ""})
        with mock.patch.object(online, "fetch_call", side_effect=AssertionError("no request")):
            self.assertEqual(online.suggest_result(""), {"query": "", "suggestion": ""})

    def test_cli_prints_one_json_object(self):
        body = {"query": {"searchinfo": {"suggestion": "malfoy"}}}
        buffer = io.StringIO()
        with mock.patch.object(online, "fetch_call", return_value=(body, "", 0)), redirect_stdout(buffer):
            code = online.main(["suggest", "--query", "malfoid"])
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(buffer.getvalue()), {"query": "malfoid", "suggestion": "malfoy"})


class CacheKeyTests(IsolatedTestCase):
    def test_key_never_depends_on_the_api_key_value(self):
        base = options(source="unsplash", query="forest")
        self.assertEqual(online.cache_key(base, "secret-a"), online.cache_key(base, "secret-b"))

    def test_key_only_records_whether_a_key_is_configured(self):
        base = options(source="unsplash", query="forest")
        self.assertNotEqual(online.cache_key(base, "secret-a"), online.cache_key(base, ""))

    def test_key_separates_every_request_field(self):
        base = options(source="wallhaven", query="lake", sort="toplist", page=1, seed="s", fit="screen")
        variants = [
            options(source="commons", query="lake", sort="toplist", page=1, seed="s", fit="screen"),
            options(source="wallhaven", query="pond", sort="toplist", page=1, seed="s", fit="screen"),
            options(source="wallhaven", query="lake", sort="date_added", page=1, seed="s", fit="screen"),
            options(source="wallhaven", query="lake", sort="toplist", page=2, seed="s", fit="screen"),
            options(source="wallhaven", query="lake", sort="toplist", page=1, seed="t", fit="screen"),
            options(source="wallhaven", query="lake", sort="toplist", page=1, seed="s", fit="any"),
        ]
        keys = {online.cache_key(base, "")} | {online.cache_key(variant, "") for variant in variants}
        self.assertEqual(len(keys), 1 + len(variants))

    def test_key_is_stable_hex(self):
        first = online.cache_key(options(source="bing"), "")
        self.assertEqual(first, online.cache_key(options(source="bing"), ""))
        self.assertRegex(first, r"^[0-9a-f]{64}$")


class CacheTtlTests(IsolatedTestCase):
    def test_bing_and_spotlight_first_page_last_six_hours(self):
        self.assertEqual(online.search_ttl(options(source="bing", page=1)), 6 * 3600)
        self.assertEqual(online.search_ttl(options(source="spotlight", page=1)), 6 * 3600)

    def test_spotlight_deeper_pages_and_apod_are_never_cached(self):
        self.assertEqual(online.search_ttl(options(source="spotlight", page=2)), 0)
        self.assertEqual(online.search_ttl(options(source="spotlight", page=10)), 0)
        self.assertEqual(online.search_ttl(options(source="apod", page=1)), 0)

    def test_other_sources_last_twenty_minutes(self):
        self.assertEqual(online.search_ttl(options(source="bing", page=2)), 20 * 60)
        for source in ("wallhaven", "commons", "openverse", "cleveland", "picsum", "unsplash", "pexels"):
            with self.subTest(source=source):
                self.assertEqual(online.search_ttl(options(source=source)), 20 * 60)

    def test_suggest_lasts_seven_days(self):
        self.assertEqual(online.SUGGEST_TTL, 7 * 86400)

    def test_entries_expire_after_their_ttl(self):
        online.write_cached("abc", {"x": 1}, now=1000.0)
        self.assertEqual(online.read_cached("abc", 60, now=1059.0), {"x": 1})
        self.assertIsNone(online.read_cached("abc", 60, now=1060.0))
        self.assertIsNone(online.read_cached("abc", 60, now=990.0))

    def test_unreadable_cache_file_is_a_miss(self):
        online.cache_path("bad").write_text("{not json", encoding="utf-8")
        self.assertIsNone(online.read_cached("bad", 60, now=1.0))
        online.cache_path("shape").write_text("[1, 2]", encoding="utf-8")
        self.assertIsNone(online.read_cached("shape", 60, now=1.0))


def search_reply(source="wallhaven", entries=None):
    return online.result_object(options(source=source), entries=entries or [])


def spotlight_reply():
    entries = [
        online.make_entry("aaaa1111bbbb2222", "A", "", "https://img/a.jpg", "https://img/a.jpg", 3840, 2160, 0),
        online.make_entry("cccc3333dddd4444", "B", "", "https://img/b.jpg", "https://img/b.jpg", 3840, 2160, 0),
    ]
    return online.result_object(options(source="spotlight"), entries=entries, has_more=True)


class CacheRoundTripTests(IsolatedTestCase):
    def test_identical_search_is_served_from_cache(self):
        with mock.patch.object(online, "run_search", return_value=search_reply()) as run:
            first = online.search_result(options(source="wallhaven", query="lake"))
            second = online.search_result(options(source="wallhaven", query="lake"))
        self.assertEqual(run.call_count, 1)
        self.assertEqual(first, second)
        self.assertEqual(len(list(self.cache_dir.glob("*.json"))), 1)

    def test_error_replies_are_never_cached(self):
        failed = online.result_object(options(source="wallhaven"), error="offline")
        with mock.patch.object(online, "run_search", return_value=failed) as run:
            online.search_result(options(source="wallhaven"))
            online.search_result(options(source="wallhaven"))
        self.assertEqual(run.call_count, 2)
        self.assertEqual(list(self.cache_dir.glob("*.json")), [])

    def test_no_cache_neither_reads_nor_writes(self):
        with mock.patch.object(online, "run_search", return_value=search_reply()) as run:
            online.search_result(options(source="wallhaven"), no_cache=True)
            self.assertEqual(list(self.cache_dir.glob("*.json")), [])
            online.search_result(options(source="wallhaven"))
            online.search_result(options(source="wallhaven"), no_cache=True)
        self.assertEqual(run.call_count, 3)

    def test_uncacheable_sources_always_run(self):
        with mock.patch.object(online, "run_search", return_value=search_reply("apod")) as run:
            online.search_result(options(source="apod"))
            online.search_result(options(source="apod"))
        self.assertEqual(run.call_count, 2)
        self.assertEqual(list(self.cache_dir.glob("*.json")), [])

    def test_atomic_write_leaves_no_temp_files(self):
        online.write_cached("abc", {"x": 1})
        self.assertEqual(list(self.cache_dir.glob(".tmp-*")), [])
        self.assertEqual(online.read_cached("abc", 60), {"x": 1})

    def test_cli_no_cache_flag_reaches_search(self):
        with mock.patch.object(online, "run_search", return_value=search_reply()) as run, redirect_stdout(io.StringIO()):
            online.main(["search", "--source", "wallhaven", "--no-cache"])
            online.main(["search", "--source", "wallhaven", "--no-cache"])
        self.assertEqual(run.call_count, 2)
        self.assertEqual(list(self.cache_dir.glob("*.json")), [])

    def test_suggest_is_cached_for_a_week_but_failures_are_not(self):
        body = {"query": {"searchinfo": {"suggestion": "malfoy"}}}
        with mock.patch.object(online, "fetch_call", return_value=(body, "", 0)) as fetch:
            self.assertEqual(online.suggest_result("malfoid")["suggestion"], "malfoy")
            self.assertEqual(online.suggest_result("malfoid")["suggestion"], "malfoy")
        self.assertEqual(fetch.call_count, 1)
        with mock.patch.object(online, "fetch_call", return_value=(None, "offline", 0)) as fetch:
            self.assertEqual(online.suggest_result("zebra")["suggestion"], "")
            self.assertEqual(online.suggest_result("zebra")["suggestion"], "")
        self.assertEqual(fetch.call_count, 2)


class PruneTests(IsolatedTestCase):
    def test_old_files_are_removed_only_from_an_idle_directory(self):
        now = 10_000_000.0
        old = self.cache_dir / "old.json"
        fresh = self.cache_dir / "fresh.json"
        old.write_text("{}", encoding="utf-8")
        fresh.write_text("{}", encoding="utf-8")
        os.utime(old, (now - 3 * 86400, now - 3 * 86400))
        os.utime(fresh, (now - 60, now - 60))
        os.utime(self.cache_dir, (now - 7200, now - 7200))
        online.prune_cache(now=now)
        self.assertFalse(old.exists())
        self.assertTrue(fresh.exists())

    def test_busy_directory_is_not_pruned(self):
        now = 10_000_000.0
        old = self.cache_dir / "old.json"
        old.write_text("{}", encoding="utf-8")
        os.utime(old, (now - 3 * 86400, now - 3 * 86400))
        os.utime(self.cache_dir, (now - 60, now - 60))
        online.prune_cache(now=now)
        self.assertTrue(old.exists())


class ThumbTests(IsolatedTestCase):
    def make_cached_thumb(self, entry_id):
        thumbs = self.cache_dir / "thumbs"
        thumbs.mkdir(exist_ok=True)
        (thumbs / (entry_id + ".jpg")).write_bytes(b"jpeg")
        return thumbs / (entry_id + ".jpg")

    def test_cached_thumb_replaces_thumb_and_keeps_full(self):
        path = self.make_cached_thumb("aaaa1111bbbb2222")
        first, second = online.with_cached_thumbs(spotlight_reply())["entries"]
        self.assertEqual(first["thumb"], path.as_uri())
        self.assertTrue(first["thumb"].startswith("file://"))
        self.assertEqual(first["full"], "https://img/a.jpg")
        self.assertEqual(second["thumb"], "https://img/b.jpg")

    def test_other_sources_are_left_alone(self):
        self.make_cached_thumb("aaaa1111bbbb2222")
        output = spotlight_reply()
        output["source"] = "bing"
        self.assertEqual(online.with_cached_thumbs(output)["entries"][0]["thumb"], "https://img/a.jpg")

    def test_candidates_skip_cached_and_cap_at_twelve(self):
        self.make_cached_thumb("aaaa1111bbbb2222")
        self.assertEqual([c["id"] for c in online.thumb_candidates(spotlight_reply())], ["cccc3333dddd4444"])
        many = online.result_object(options(source="spotlight"), entries=[
            online.make_entry("e%02d" % index, "", "", "https://img/%d.jpg" % index, "", 3840, 2160, 0)
            for index in range(20)
        ])
        self.assertEqual(len(online.thumb_candidates(many)), 12)
        self.assertEqual(online.thumb_candidates(search_reply()), [])

    def test_main_prints_before_handing_off_prefetch(self):
        buffer = io.StringIO()
        with mock.patch.object(online, "run_search", return_value=spotlight_reply()), redirect_stdout(buffer):
            self.assertEqual(online.main(["search", "--source", "spotlight"]), 0)
        printed = json.loads(buffer.getvalue())
        self.assertEqual(printed["entries"][0]["thumb"], "https://img/a.jpg")
        self.prefetch.assert_called_once()
        self.assertEqual([c["id"] for c in self.prefetch.call_args[0][0]],
                         ["aaaa1111bbbb2222", "cccc3333dddd4444"])

    def test_cached_spotlight_reply_gets_local_thumbs_on_later_runs(self):
        with mock.patch.object(online, "run_search", return_value=spotlight_reply()) as run:
            with redirect_stdout(io.StringIO()):
                online.main(["search", "--source", "spotlight"])
            self.make_cached_thumb("aaaa1111bbbb2222")
            buffer = io.StringIO()
            with redirect_stdout(buffer):
                online.main(["search", "--source", "spotlight"])
        self.assertEqual(run.call_count, 1)
        printed = json.loads(buffer.getvalue())
        self.assertTrue(printed["entries"][0]["thumb"].startswith("file://"))
        self.assertEqual(printed["entries"][0]["full"], "https://img/a.jpg")

    def test_no_prefetch_without_magick(self):
        with mock.patch.object(online, "MAGICK", "/nonexistent/magick"), \
                mock.patch.object(online.subprocess, "Popen") as popen:
            REAL_START_PREFETCH([{"id": "aaaa1111bbbb2222", "full": "https://img/a.jpg"}])
        popen.assert_not_called()

    def test_fetch_thumb_writes_small_jpeg_atomically(self):
        def fake_run(argv, **kwargs):
            if argv[0] == "curl":
                Path(argv[argv.index("-o") + 1]).write_bytes(b"original")
                self.assertEqual(argv[-1], "https://img/a.jpg")
            else:
                self.assertIn("480x", argv)
                Path(argv[-1]).write_bytes(b"small")
            return subprocess.CompletedProcess(argv, 0)

        with mock.patch.object(online.subprocess, "run", side_effect=fake_run):
            online.fetch_thumb({"id": "aaaa1111bbbb2222", "full": "https://img/a.jpg"})
        final = self.cache_dir / "thumbs" / "aaaa1111bbbb2222.jpg"
        self.assertEqual(final.read_bytes(), b"small")
        self.assertEqual(sorted(p.name for p in (self.cache_dir / "thumbs").iterdir()), [final.name])

    def test_failed_download_leaves_no_thumb(self):
        with mock.patch.object(online.subprocess, "run",
                               side_effect=subprocess.CalledProcessError(22, "curl")):
            online.fetch_thumb({"id": "aaaa1111bbbb2222", "full": "https://img/a.jpg"})
        thumbs = self.cache_dir / "thumbs"
        self.assertEqual(list(thumbs.iterdir()), [])


class TopicTests(IsolatedTestCase):
    def test_wallhaven_anime_is_a_category_and_dark_a_colour(self):
        call = online.build_wallhaven(options(source="wallhaven", topics=["anime"]), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["categories"], ["010"])
        self.assertNotIn("q", query)
        self.assertEqual(query["sorting"], ["toplist"])
        call = online.build_wallhaven(options(source="wallhaven", topics=["dark"]), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["colors"], ["000000"])
        self.assertEqual(query["categories"], ["111"])

    def test_topic_terms_join_the_user_query_on_search_sources(self):
        call = online.build_wallhaven(options(source="wallhaven", query="lake", topics=["nature"]), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["q"], ["lake nature"])
        self.assertEqual(query["sorting"], ["relevance"])

    def test_two_topics_are_anded_on_wallhaven(self):
        call = online.build_wallhaven(options(source="wallhaven", topics=["anime", "dark"]), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["categories"], ["010"])
        self.assertEqual(query["colors"], ["000000"])
        call = online.build_wallhaven(options(source="wallhaven", topics=["space", "minimal"]), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["q"], ["space minimal"])

    def test_two_topics_are_anded_on_commons(self):
        call = online.build_commons(options(source="commons", query="lake", topics=["nature", "dark"]), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["gsrsearch"], ["lake nature night filetype:bitmap filew:>1919"])
        self.assertNotIn("gsrsort", query)

    def test_topic_only_commons_search_uses_its_terms_not_featured(self):
        call = online.build_commons(options(source="commons", topics=["art"]), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["gsrsearch"], ["painting filetype:bitmap filew:>1919"])
        self.assertNotIn("gsrsort", query)

    def test_openverse_and_cleveland_fall_back_to_their_defaults(self):
        call = online.build_openverse(options(source="openverse"), "")[0]
        self.assertEqual(urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)["q"], ["landscape"])
        call = online.build_openverse(options(source="openverse", topics=["animals"]), "")[0]
        self.assertEqual(urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)["q"], ["animal"])
        call = online.build_cleveland(options(source="cleveland", topics=["art"]), "")[0]
        self.assertEqual(urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)["q"], ["landscape"])
        call = online.build_cleveland(options(source="cleveland", query="cat", topics=["art"]), "")[0]
        self.assertEqual(urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)["q"], ["cat"])

    def test_unsupported_pairs_make_no_request(self):
        boom = mock.patch.object(online, "run_calls", side_effect=AssertionError("no request"))
        with boom:
            for source, topics in (("picsum", ["nature"]), ("commons", ["anime"]), ("bing", ["nature", "anime"])):
                with self.subTest(source=source, topics=topics):
                    result = online.run_search(options(source=source, topics=topics))
                    self.assertEqual(result["error"], "unsupported")
                    self.assertEqual(result["entries"], [])
                    self.assertEqual(result["hidden"], 0)

    def test_unsupported_reply_is_not_cached(self):
        with mock.patch.object(online, "run_calls", side_effect=AssertionError("no request")):
            online.search_result(options(source="picsum", topics=["city"]))
        self.assertEqual(list(self.cache_dir.glob("*.json")), [])

    def test_apod_supports_only_space_and_keeps_everything(self):
        for topic in online.TOPICS:
            self.assertEqual(online.topic_mapping("apod", topic) is not None, topic == "space")
        items = [
            {"date": "2026-10-20", "media_type": "image", "title": "Cat in a box", "url": "https://a/n.jpg",
             "hdurl": "https://a/hd/n.jpg", "copyright": "Jane"},
        ]
        with mock.patch.object(online, "run_calls", return_value=[(items, "", 0)]):
            result = online.run_search(options(source="apod", topics=["space"]))
        self.assertEqual(len(result["entries"]), 1)

    def test_every_topic_has_an_id_and_label(self):
        self.assertEqual(list(online.TOPICS), [
            "nature", "city", "space", "anime", "art", "minimal", "dark", "animals",
        ])
        self.assertEqual(online.TOPICS["dark"]["label"], "Dark")

    def test_feed_topic_keywords_filter_locally_and_anded(self):
        body = {"images": [
            {"urlbase": "/th?id=OHR.A_EN-US1", "title": "Night sky over the lake", "copyright": "© A"},
            {"urlbase": "/th?id=OHR.B_EN-US2", "title": "Desert dunes", "copyright": "© B"},
            {"urlbase": "/th?id=OHR.C_EN-US3", "title": "Lighthouse at dusk", "copyright": "© C"},
        ]}
        with mock.patch.object(online, "run_calls", return_value=[(body, "", 0)]):
            dark = online.run_search(options(source="bing", topics=["dark"]))
            both = online.run_search(options(source="bing", topics=["dark", "nature"]))
        self.assertEqual([entry["id"] for entry in dark["entries"]], ["OHR_A"])
        self.assertEqual(both["entries"][0]["id"], "OHR_A")
        self.assertEqual(len(both["entries"]), 1)
        self.assertEqual(dark["hidden"], 0)

    def test_keyword_match_is_whole_word(self):
        body = {"images": [{"urlbase": "/th?id=OHR.S_EN-US1", "title": "Season opener", "copyright": "c"}]}
        with mock.patch.object(online, "run_calls", return_value=[(body, "", 0)]):
            result = online.run_search(options(source="bing", topics=["space"]))
        self.assertEqual(result["entries"], [])

    def test_topics_change_the_cache_key(self):
        base = options(source="wallhaven", query="lake")
        keys = {
            online.cache_key(base, ""),
            online.cache_key(options(source="wallhaven", query="lake", topics=["nature"]), ""),
            online.cache_key(options(source="wallhaven", query="lake", topics=["nature", "dark"]), ""),
            online.cache_key(options(source="wallhaven", query="lake", topics=["dark", "nature"]), ""),
        }
        self.assertEqual(len(keys), 4 - 1)
        self.assertEqual(
            online.cache_key(options(source="wallhaven", topics=["dark", "nature"]), ""),
            online.cache_key(options(source="wallhaven", topics=["nature", "dark"]), ""),
        )

    def test_wallhaven_tag_key_changes_the_cache_key(self):
        base = options(source="wallhaven")
        self.assertNotEqual(
            online.cache_key(base, ""),
            online.cache_key(options(source="wallhaven", wallhaven_tag="1863"), ""),
        )

    def test_wallhaven_tag_replaces_the_query(self):
        call = online.build_wallhaven(options(source="wallhaven", query="robot", wallhaven_tag="1863"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["q"], ["id:1863"])
        self.assertEqual(query["sorting"], ["relevance"])
        call = online.build_wallhaven(options(source="wallhaven", topics=["nature"], wallhaven_tag="1863"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["q"], ["id:1863"])

    def test_wallhaven_tag_keeps_topic_filters(self):
        call = online.build_wallhaven(options(source="wallhaven", topics=["dark"], wallhaven_tag="1863"), "")[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(call.url).query)
        self.assertEqual(query["colors"], ["000000"])

    def test_wallhaven_tag_does_not_touch_other_sources(self):
        plain = online.build_commons(options(source="commons"), "")[0].url
        tagged = online.build_commons(options(source="commons", wallhaven_tag="1863"), "")[0].url
        self.assertEqual(plain, tagged)

    def test_cli_parses_topics_and_wallhaven_tag(self):
        args = online.parse_arguments([
            "search", "--source", "wallhaven", "--topic", "anime", "--topic", "dark", "--wallhaven-tag", "1863",
        ])
        self.assertEqual(args.topic, ["anime", "dark"])
        self.assertEqual(args.wallhaven_tag, "1863")
        with redirect_stdout(io.StringIO()):
            with self.assertRaises(SystemExit) as unknown:
                online.parse_arguments(["search", "--source", "wallhaven", "--topic", "robots"])
        self.assertEqual(unknown.exception.code, 2)

    def test_main_passes_topics_and_numeric_tag_only(self):
        seen = []

        def capture(options):
            seen.append(options)
            return online.result_object(options)

        with mock.patch.object(online, "run_search", side_effect=capture), redirect_stdout(io.StringIO()):
            online.main(["search", "--source", "wallhaven", "--topic", "nature", "--wallhaven-tag", "1863"])
            online.main(["search", "--source", "wallhaven", "--wallhaven-tag", "robot; drop"])
        self.assertEqual(seen[0].topics, ("nature",))
        self.assertEqual(seen[0].wallhaven_tag, "1863")
        self.assertEqual(seen[1].wallhaven_tag, "")

    def test_entries_carry_tags_the_api_already_returns(self):
        body = {"page_count": 1, "results": [{
            "id": "4e9974ae-da9a-4af0-8f98-d3c2304a5280", "url": "https://upload.example/x.jpg",
            "width": 3000, "height": 2000, "tags": [{"name": "robot"}, {"name": "metal"}, "junk"],
        }]}
        entry = online.parse_openverse(options(source="openverse"), [body])["entries"][0]
        self.assertEqual(entry["tags"], ["robot", "metal"])
        photo = {"id": "abc", "width": 4000, "height": 2667, "urls": {"raw": "https://images.unsplash.com/p"},
                 "tags": [{"type": "search", "title": "forest"}]}
        entry = online.parse_unsplash(options(source="unsplash"), [[photo]])["entries"][0]
        self.assertEqual(entry["tags"], ["forest"])
        entry = online.parse_wallhaven(options(source="wallhaven"), [{"data": [wallhaven_item("a", 3840, 2160)]}])
        self.assertEqual(entry["entries"][0]["tags"], [])

    def test_openverse_entry_id_is_redashed_to_uuid(self):
        self.assertEqual(
            online.openverse_uuid("4e9974aeda9a4af08f98d3c2304a5280"),
            "4e9974ae-da9a-4af0-8f98-d3c2304a5280",
        )
        self.assertIsNone(online.openverse_uuid("not-a-uuid"))
        self.assertIsNone(online.openverse_uuid("4e9974aeda9a4af08f98d3c2304a528"))


class TagsTests(IsolatedTestCase):
    def test_wallhaven_tags_parse_names_and_ids(self):
        body = {"data": {"id": "94x38z", "tags": [
            {"id": 1863, "name": "robot", "alias": "", "category": "Sci-Fi", "purity": "sfw"},
            {"id": 7, "name": "metal"},
            {"id": 9, "name": ""},
        ]}}
        with mock.patch.object(online, "fetch_call", return_value=(body, "", 0)) as fetch:
            result = online.tags_result("wallhaven", "94x38z")
        self.assertEqual(result, {"tags": [{"name": "robot", "wallhavenId": 1863}, {"name": "metal", "wallhavenId": 7}]})
        self.assertEqual(fetch.call_args[0][0].url, "https://wallhaven.cc/api/v1/w/94x38z")

    def test_openverse_tags_use_redashed_uuid(self):
        body = {"id": "4e9974ae-da9a-4af0-8f98-d3c2304a5280", "tags": [{"name": "robot", "accuracy": 0.9}]}
        with mock.patch.object(online, "fetch_call", return_value=(body, "", 0)) as fetch:
            result = online.tags_result("openverse", "4e9974aeda9a4af08f98d3c2304a5280")
        self.assertEqual(result, {"tags": [{"name": "robot"}]})
        self.assertEqual(
            fetch.call_args[0][0].url,
            "https://api.openverse.org/v1/images/4e9974ae-da9a-4af0-8f98-d3c2304a5280/",
        )

    def test_other_sources_return_no_tags_without_a_request(self):
        with mock.patch.object(online, "fetch_call", side_effect=AssertionError("no request")):
            self.assertEqual(online.tags_result("commons", "11"), {"tags": []})
            self.assertEqual(online.tags_result("unsplash", "abc"), {"tags": []})

    def test_invalid_openverse_id_is_a_failure_without_a_request(self):
        with mock.patch.object(online, "fetch_call", side_effect=AssertionError("no request")):
            self.assertEqual(online.tags_result("openverse", "nope"), {"tags": [], "error": "failed"})

    def test_wallhaven_id_is_checked_before_building_the_url(self):
        with mock.patch.object(online, "fetch_call", side_effect=AssertionError("no request")):
            self.assertEqual(online.tags_result("wallhaven", "../x"), {"tags": [], "error": "failed"})

    def test_errors_are_reported_and_not_cached(self):
        with mock.patch.object(online, "fetch_call", return_value=(None, "limited", 30)) as fetch:
            self.assertEqual(online.tags_result("wallhaven", "94x38z"), {"tags": [], "error": "limited"})
            online.tags_result("wallhaven", "94x38z")
        self.assertEqual(fetch.call_count, 2)
        self.assertEqual(list(self.cache_dir.glob("*.json")), [])

    def test_successful_tags_are_cached_for_seven_days(self):
        body = {"data": {"tags": [{"id": 1, "name": "robot"}]}}
        with mock.patch.object(online, "fetch_call", return_value=(body, "", 0)) as fetch:
            first = online.tags_result("wallhaven", "94x38z")
            second = online.tags_result("wallhaven", "94x38z")
            fresh = online.tags_result("wallhaven", "94x38z", no_cache=True)
        self.assertEqual(first, second)
        self.assertEqual(fresh, first)
        self.assertEqual(fetch.call_count, 2)
        self.assertEqual(online.TAG_TTL, 7 * 86400)

    def test_prune_keeps_tag_replies_for_their_ttl(self):
        now = 10_000_000.0
        tags = self.cache_dir / "tags-abc.json"
        search = self.cache_dir / "search.json"
        for path in (tags, search):
            path.write_text("{}", encoding="utf-8")
            os.utime(path, (now - 3 * 86400, now - 3 * 86400))
        os.utime(self.cache_dir, (now - 7200, now - 7200))
        online.prune_cache(now=now)
        self.assertTrue(tags.exists())
        self.assertFalse(search.exists())

    def test_cli_prints_tags_json(self):
        body = {"data": {"tags": [{"id": 1863, "name": "robot"}]}}
        buffer = io.StringIO()
        with mock.patch.object(online, "fetch_call", return_value=(body, "", 0)), redirect_stdout(buffer):
            code = online.main(["tags", "--source", "wallhaven", "--id", "94x38z"])
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(buffer.getvalue()), {"tags": [{"name": "robot", "wallhavenId": 1863}]})


if __name__ == "__main__":
    unittest.main()
