# -*- coding: utf-8 -*-
"""Request validation and worker payload building for zColly-LF."""

from __future__ import annotations

from typing import Any, Dict, List
from urllib.parse import urlparse

from . import proto

MAX_URLS = 20
MAX_PAGES = 100
MAX_DEPTH = 4


def _bad(msg: str) -> None:
    raise proto.ProtocolError(proto.E_BAD_REQUEST, msg)


def validate_url(u: Any, field: str = "url") -> str:
    if not isinstance(u, str) or not u.strip():
        raise proto.ProtocolError(proto.E_INVALID_URL, "%s is required" % field)
    u = u.strip()
    try:
        p = urlparse(u)
    except Exception:  # noqa: BLE001
        raise proto.ProtocolError(proto.E_INVALID_URL, "invalid %s: %s" % (field, u))
    if p.scheme not in ("http", "https") or not p.netloc:
        raise proto.ProtocolError(proto.E_INVALID_URL, "only http/https URLs are supported: %s" % u)
    return u


def _int_param(p: Dict[str, Any], key: str, default: int, lo: int, hi: int) -> int:
    v = p.get(key, default)
    if v is None:
        return default
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        _bad("%s must be a number" % key)
    v = int(v)
    if v < lo:
        v = lo
    if v > hi:
        v = hi
    return v


def _bool_param(p: Dict[str, Any], key: str, default: bool) -> bool:
    v = p.get(key, default)
    if isinstance(v, bool):
        return v
    if isinstance(v, str):
        return v.strip().lower() in ("1", "true", "yes", "on")
    return bool(v)


def _string_list(p: Dict[str, Any], key: str, limit: int = MAX_URLS) -> List[str]:
    v = p.get(key)
    if v is None:
        return []
    if isinstance(v, str):
        v = [v]
    if not isinstance(v, list):
        _bad("%s must be an array" % key)
    out: List[str] = []
    for item in v:
        if not isinstance(item, str) or not item.strip():
            _bad("%s must contain non-empty strings" % key)
        out.append(item.strip())
    if len(out) > limit:
        raise proto.ProtocolError(proto.E_TOO_MANY_URLS, "%s allows at most %d entries" % (key, limit))
    return out


def _common_crawl(p: Dict[str, Any], mode: str) -> Dict[str, Any]:
    single = p.get("url")
    if single is not None:
        single = validate_url(single)
    starts = []
    for key in ("start_urls", "urls"):
        for u in _string_list(p, key):
            starts.append(validate_url(u, key))
    if not single and not starts:
        raise proto.ProtocolError(proto.E_INVALID_URL, "url or start_urls/urls is required")
    if len(starts) > MAX_URLS:
        raise proto.ProtocolError(proto.E_TOO_MANY_URLS, "too many start URLs")
    job: Dict[str, Any] = {
        "mode": mode,
        "max_depth": _int_param(p, "max_depth", 1, 0, MAX_DEPTH),
        "max_pages": _int_param(p, "max_pages", 20, 1, MAX_PAGES),
        "same_domain": _bool_param(p, "same_domain", True),
        "allowed_domains": _string_list(p, "allowed_domains", 20),
        "delay_ms": _int_param(p, "delay_ms", 0, 0, 2000),
        "parallelism": _int_param(p, "parallelism", 3, 1, 8),
        "timeout_ms": _int_param(p, "timeout_ms", 15000, 2000, 60000),
    }
    if single:
        job["url"] = single
    if starts:
        job["start_urls"] = starts[:MAX_URLS]
    inc = p.get("include_pattern")
    if isinstance(inc, str) and inc.strip():
        job["include_pattern"] = inc.strip()
    exc = p.get("exclude_pattern")
    if isinstance(exc, str) and exc.strip():
        job["exclude_pattern"] = exc.strip()
    ua = p.get("user_agent")
    if isinstance(ua, str) and ua.strip():
        job["user_agent"] = ua.strip()
    return job


def _rules(p: Dict[str, Any]) -> Dict[str, Any]:
    rules = p.get("rules")
    if not isinstance(rules, dict):
        raise proto.ProtocolError(proto.E_INVALID_RULE, "rules must be an object")
    fields = rules.get("fields")
    if not isinstance(fields, list) or not fields:
        raise proto.ProtocolError(proto.E_INVALID_RULE, "rules.fields must be a non-empty array")
    if len(fields) > 30:
        raise proto.ProtocolError(proto.E_INVALID_RULE, "rules.fields allows at most 30 fields")
    out_fields = []
    for i, f in enumerate(fields):
        if not isinstance(f, dict):
            raise proto.ProtocolError(proto.E_INVALID_RULE, "rules.fields[%d] must be an object" % i)
        name = f.get("name")
        selector = f.get("selector")
        if not isinstance(name, str) or not name.strip():
            raise proto.ProtocolError(proto.E_INVALID_RULE, "rules.fields[%d].name is required" % i)
        if not isinstance(selector, str) or not selector.strip():
            raise proto.ProtocolError(proto.E_INVALID_RULE, "rules.fields[%d].selector is required" % i)
        attr = f.get("attr") or ""
        if not isinstance(attr, str):
            raise proto.ProtocolError(proto.E_INVALID_RULE, "rules.fields[%d].attr must be a string" % i)
        out_fields.append({"name": name.strip(), "selector": selector.strip(), "attr": attr.strip(), "all": bool(f.get("all", False))})
    row_selector = rules.get("row_selector") or ""
    if not isinstance(row_selector, str):
        raise proto.ProtocolError(proto.E_INVALID_RULE, "rules.row_selector must be a string")
    return {"row_selector": row_selector.strip(), "fields": out_fields}


def build_worker_request(mode: str, params: Dict[str, Any], cfg: Dict[str, Any]) -> Dict[str, Any]:
    if not isinstance(params, dict):
        _bad("params must be an object")
    p = dict(params)
    if mode == "fetch":
        return {"mode": "fetch", "url": validate_url(p.get("url")), "timeout_ms": _int_param(p, "timeout_ms", 15000, 2000, 60000)}
    if mode in ("crawl", "links", "sitemap", "contacts"):
        job = _common_crawl(p, mode)
        if mode == "links" and "max_depth" not in p:
            job["max_depth"] = 1
        if mode == "sitemap" and "max_depth" not in p:
            job["max_depth"] = 1
        if mode == "contacts" and "max_depth" not in p:
            job["max_depth"] = 1
        return job
    if mode == "extract":
        job = {"mode": "extract", "url": validate_url(p.get("url")), "rules": _rules(p),
               "timeout_ms": _int_param(p, "timeout_ms", 15000, 2000, 60000)}
        ua = p.get("user_agent")
        if isinstance(ua, str) and ua.strip():
            job["user_agent"] = ua.strip()
        return job
    if mode == "audit":
        single = p.get("url")
        urls = _string_list(p, "urls")
        items = []
        if single is not None:
            items.append(validate_url(single))
        items.extend(validate_url(u, "urls") for u in urls)
        if not items:
            raise proto.ProtocolError(proto.E_INVALID_URL, "url or urls is required")
        if len(items) > MAX_URLS:
            raise proto.ProtocolError(proto.E_TOO_MANY_URLS, "audit allows at most %d URLs" % MAX_URLS)
        return {"mode": "audit", "urls": items, "timeout_ms": _int_param(p, "timeout_ms", 15000, 2000, 60000)}
    if mode == "robots":
        u = validate_url(p.get("url"))
        tests = _string_list(p, "urls_to_test")
        tests = [validate_url(x, "urls_to_test") for x in tests]
        return {"mode": "robots", "url": u, "urls_to_test": tests[:MAX_URLS],
                "timeout_ms": _int_param(p, "timeout_ms", 15000, 2000, 60000)}
    raise proto.ProtocolError(proto.E_BAD_REQUEST, "unknown mode: %s" % mode)