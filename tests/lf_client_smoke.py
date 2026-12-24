# -*- coding: utf-8 -*-
"""End-to-end smoke test: talk to a running zColly-LF service over LingoFuse.

    python tests/lf_client_smoke.py [endpoint] [--shutdown-server]
"""

from __future__ import annotations

import json
import os
import sys

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(HERE, "src"))
if os.name == "nt":
    try:
        os.add_dll_directory(os.path.join(HERE, "deploy"))
    except Exception:  # noqa: BLE001
        pass
    os.environ["PATH"] = os.path.join(HERE, "deploy") + os.pathsep + os.environ.get("PATH", "")

from collylf import config  # noqa: E402

config.ensure_lingofuse_importable()
from lingofuse import C4  # noqa: E402

BOOKS = "https://books.toscrape.com/"
QUOTES = "https://quotes.toscrape.com/"

BOOK_RULES = {"row_selector": "article.product_pod", "fields": [
    {"name": "title", "selector": "h3 a", "attr": "title"},
    {"name": "price", "selector": "p.price_color"},
    {"name": "availability", "selector": "p.instock.availability"},
    {"name": "link", "selector": "h3 a", "attr": "href"},
]}
QUOTE_RULES = {"row_selector": "div.quote", "fields": [
    {"name": "text", "selector": "span.text"},
    {"name": "author", "selector": "small.author"},
    {"name": "tags", "selector": "a.tag", "all": True},
]}


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    endpoint = args[0] if args else "ipc:colly"
    shutdown = "--shutdown-server" in sys.argv
    client = C4("Colly", endpoint, timeout=240000)
    checks = []
    details = {}

    def check(name, cond, detail=""):
        checks.append((name, bool(cond)))
        details[name] = str(detail)[:300]
        print("[%s] %s %s" % ("PASS" if cond else "FAIL", name, detail))

    info = client.json_call("colly.info", {})
    idata = info.get("data", {})
    check("info", info.get("ok") and idata.get("backend") == "gocolly/colly" and idata.get("worker_available") is True,
          "version=%s backend=%s colly=%s" % (idata.get("version"), idata.get("backend"), idata.get("backend_version")))

    health = client.json_call("colly.health", {})
    hdata = health.get("data", {})
    check("health", health.get("ok") and hdata.get("backend_ready") is True and hdata.get("status") == "ready", "status=%s" % hdata.get("status"))

    ping = client.json_call("colly.ping", {"note": "smoke"})
    check("ping", ping.get("ok") and ping.get("data", {}).get("pong") is True)

    f = client.json_call("colly.fetch", {"url": BOOKS})
    fd = f.get("data", {})
    check("fetch_books", f.get("ok") and fd.get("status") == 200 and "Books to Scrape" in (fd.get("title") or "") and fd.get("links_count", 0) >= 50,
          "title=%r links=%s text=%s" % (fd.get("title"), fd.get("links_count"), fd.get("text_len")))

    fb = client.json_call("colly.fetch", {"url": QUOTES, "save_blob": True, "blob_format": "text"})
    fbd = fb.get("data", {})
    blob = fbd.get("blob") or {}
    blob_text = ""
    if blob.get("path") and os.path.isfile(blob.get("path")):
        with open(blob.get("path"), "r", encoding="utf-8", errors="replace") as fh:
            blob_text = fh.read(2000)
    check("fetch_blob_text", fb.get("ok") and blob.get("name", "").endswith(".txt") and os.path.getsize(blob.get("path")) == blob.get("size") and "Einstein" in blob_text,
          "name=%s size=%s" % (blob.get("name"), blob.get("size")))

    ex = client.json_call("colly.extract", {"url": QUOTES, "rules": QUOTE_RULES})
    ed = ex.get("data", {})
    authors = [r.get("map", {}).get("author", "") for r in ed.get("rows") or []]
    check("extract_quotes", ex.get("ok") and ed.get("row_count") == 10 and any("Einstein" in a for a in authors),
          "rows=%s authors=%s" % (ed.get("row_count"), authors[:3]))

    eb = client.json_call("colly.extract", {"url": BOOKS, "rules": BOOK_RULES})
    ebd = eb.get("data", {})
    rows = ebd.get("rows") or []
    check("extract_books", eb.get("ok") and ebd.get("row_count") == 20 and rows and rows[0].get("map", {}).get("price", "").startswith("£"),
          "rows=%s first=%s price=%s" % (ebd.get("row_count"), rows[0]["map"].get("title") if rows else "", rows[0]["map"].get("price") if rows else ""))

    cr = client.json_call("colly.crawl", {"url": QUOTES, "max_depth": 1, "max_pages": 6, "delay_ms": 30, "parallelism": 2})
    cd = cr.get("data", {})
    check("crawl_quotes", cr.get("ok") and 2 <= cd.get("total_pages", 0) <= 6 and cd.get("total_links", 0) >= 20,
          "pages=%s links=%s elapsed=%sms" % (cd.get("total_pages"), cd.get("total_links"), cd.get("elapsed_ms")))

    cb = client.json_call("colly.crawl", {"url": BOOKS, "max_depth": 0, "max_pages": 1, "save_blob": True})
    cbd = cb.get("data", {})
    b2 = cbd.get("blob") or {}
    check("crawl_blob_json", cb.get("ok") and b2.get("name", "").endswith(".json") and os.path.getsize(b2.get("path")) == b2.get("size") and b2.get("size", 0) > 300,
          "name=%s size=%s pages=%s" % (b2.get("name"), b2.get("size"), cbd.get("total_pages")))

    lk = client.json_call("colly.links", {"url": QUOTES, "max_depth": 1, "max_pages": 6})
    ld = lk.get("data", {})
    check("links_quotes", lk.get("ok") and ld.get("total_links", 0) >= 20 and any("/page/2/" in l.get("url", "") for l in ld.get("links") or []),
          "links=%s internal=%s external=%s" % (ld.get("total_links"), ld.get("internal_links"), ld.get("external_links")))

    au = client.json_call("colly.audit", {"urls": [BOOKS, "https://books.toscrape.com/catalogue/a-light-in-the-attic_1000/index.html", "https://books.toscrape.com/this-page-does-not-exist-404"]})
    ad = au.get("data", {})
    items = ad.get("items") or []
    check("audit_404", au.get("ok") and ad.get("count") == 3 and any(it.get("status") == 404 for it in items) and items and items[0].get("h1_count", 0) >= 1,
          "count=%s ok=%s err=%s statuses=%s" % (ad.get("count"), ad.get("ok_count"), ad.get("error_count"), [it.get("status") for it in items]))

    rb = client.json_call("colly.robots", {"url": "https://www.python.org/", "urls_to_test": ["https://www.python.org/about/", "https://www.python.org/search/?q=crawler"]})
    rbd = rb.get("data", {})
    check("robots_python", rb.get("ok") and rbd.get("found") is True and rbd.get("status") == 200 and len(rbd.get("rules") or []) >= 2 and len(rbd.get("checked") or []) == 3,
          "status=%s rules=%s checked=%s" % (rbd.get("status"), len(rbd.get("rules") or []), [(c.get("allowed"), c.get("rule")) for c in rbd.get("checked") or []]))

    rbm = client.json_call("colly.robots", {"url": BOOKS})
    rbmd = rbm.get("data", {})
    check("robots_missing", rbm.get("ok") and rbmd.get("found") is False and rbmd.get("status") == 404 and rbmd.get("checked", [{}])[0].get("allowed") is True,
          "status=%s checked=%s" % (rbmd.get("status"), rbmd.get("checked")))

    sm = client.json_call("colly.sitemap", {"url": QUOTES, "max_depth": 0, "max_pages": 3})
    smd = sm.get("data", {})
    check("sitemap_quotes", sm.get("ok") and smd.get("url_count", 0) >= 1 and "<urlset" in (smd.get("xml") or ""),
          "urls=%s xml_len=%s" % (smd.get("url_count"), len(smd.get("xml") or "")))

    ct = client.json_call("colly.contacts", {"url": "https://www.python.org/", "max_depth": 1, "max_pages": 6, "delay_ms": 20})
    ctd = ct.get("data", {})
    check("contacts_python", ct.get("ok") and ctd.get("pages_scanned", 0) >= 1 and (len(ctd.get("external_domains") or []) + len(ctd.get("social_links") or []) + len(ctd.get("assets") or [])) > 0,
          "pages=%s ext_domains=%s social=%s assets=%s" % (ctd.get("pages_scanned"), len(ctd.get("external_domains") or []), len(ctd.get("social_links") or []), len(ctd.get("assets") or [])))

    bad = client.json_call("colly.fetch", {"url": "not-a-url"})
    check("error_invalid_url", bad.get("ok") is False and bad.get("error", {}).get("code") == "INVALID_URL", "code=%s" % bad.get("error", {}).get("code"))

    bad2 = client.json_call("colly.extract", {"url": QUOTES, "rules": {"fields": []}})
    check("error_invalid_rule", bad2.get("ok") is False and bad2.get("error", {}).get("code") == "INVALID_RULE", "code=%s" % bad2.get("error", {}).get("code"))

    bad3 = client.json_call("colly.audit", {"urls": ["https://example.com/"] * 21})
    check("error_too_many_urls", bad3.get("ok") is False and bad3.get("error", {}).get("code") == "TOO_MANY_URLS", "code=%s" % bad3.get("error", {}).get("code"))

    bye = client.json_call("colly.bye", {"reason": "smoke done"})
    check("bye", bye.get("ok") and bye.get("data", {}).get("bye") is True)

    if shutdown:
        try:
            client.json_call("colly.shutdown", {"reason": "smoke"})
        except Exception:  # noqa: BLE001
            pass

    passed = sum(1 for _, ok in checks if ok)
    out = {"ok": passed == len(checks), "passed": passed, "total": len(checks),
           "results": [{"name": n, "ok": ok, "detail": details.get(n, "")} for n, ok in checks]}
    with open(os.path.join(HERE, "lf_smoke_out.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    print("LF_SMOKE_OK %d/%d" % (passed, len(checks)) if passed == len(checks) else "LF_SMOKE_FAIL %d/%d" % (passed, len(checks)), flush=True)
    try:
        C4.full_cleanup()
    except Exception:  # noqa: BLE001
        pass
    return 0 if passed == len(checks) else 1


if __name__ == "__main__":
    code = 1
    try:
        code = main()
    except Exception as exc:  # noqa: BLE001
        print("LF_SMOKE FAIL:", type(exc).__name__, exc, flush=True)
    sys.stdout.flush()
    sys.stderr.flush()
    os._exit(code)