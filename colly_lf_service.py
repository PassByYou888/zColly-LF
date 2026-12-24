# -*- coding: utf-8 -*-
"""Command line entry point for the zColly-LF service (App "Colly", endpoint ipc:colly).

    python colly_lf_service.py                 # bind ipc:colly and serve
    python colly_lf_service.py --endpoint ipc:colly_dev
    python colly_lf_service.py --info
    python colly_lf_service.py --health
    python colly_lf_service.py --selftest --url https://books.toscrape.com/
"""

from __future__ import annotations

import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
if SRC not in sys.path:
    sys.path.insert(0, SRC)

DEPLOY = os.path.join(HERE, "deploy")
if os.name == "nt":
    try:
        os.add_dll_directory(DEPLOY)
    except Exception:  # noqa: BLE001
        pass
    os.environ["PATH"] = DEPLOY + os.pathsep + os.environ.get("PATH", "")


class _Tee:
    def __init__(self, path):
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        self._fh = open(path, "a", encoding="utf-8", buffering=1)
        self._lock = __import__("threading").Lock()

    def log(self, msg):
        import time

        line = "%s %s" % (time.strftime("%Y-%m-%d %H:%M:%S"), msg)
        with self._lock:
            try:
                print(msg, flush=True)
            except Exception:  # noqa: BLE001
                pass
            try:
                self._fh.write(line + "\n")
                self._fh.flush()
            except Exception:  # noqa: BLE001
                pass


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="colly_lf_service", description="zColly-LF crawling, extraction and site-audit service over LingoFuse (gocolly/colly backend)")
    ap.add_argument("--config", default=None)
    ap.add_argument("--endpoint", default=None)
    ap.add_argument("--info", action="store_true")
    ap.add_argument("--health", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--url", default="https://books.toscrape.com/")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args(argv)

    from collylf import config
    from collylf.engine import CollyEngine

    cfg = config.load_config(args.config)
    if args.info or args.health or args.selftest:
        eng = CollyEngine(cfg)
        try:
            if args.info:
                print(json.dumps(eng.info(), ensure_ascii=False, indent=2))
                return 0
            if args.health:
                print(json.dumps(eng.health(), ensure_ascii=False, indent=2))
                return 0
            res = eng.fetch({"url": args.url})
            print(json.dumps({"ok": bool(res.get("ok")), "status": res.get("status"), "title": res.get("title"),
                              "links_count": res.get("links_count"), "text_len": res.get("text_len"),
                              "elapsed_ms": res.get("elapsed_ms")}, ensure_ascii=False, indent=2))
            return 0 if res.get("ok") else 1
        except Exception as exc:  # noqa: BLE001
            code = getattr(exc, "code", type(exc).__name__)
            print(json.dumps({"ok": False, "error": code, "message": str(exc)}, ensure_ascii=False))
            return 1

    from collylf.lfbridge import CollyService

    log_path = os.path.join(cfg.get("log_dir") or os.path.join(HERE, "logs"), "colly_service.log")
    tee = _Tee(log_path)
    svc = CollyService(cfg, endpoint=args.endpoint, logger=tee.log, verbose=args.verbose)
    try:
        svc.start()
    except Exception as exc:  # noqa: BLE001
        tee.log("[colly.service] failed to start: %s: %s" % (type(exc).__name__, exc))
        return 2
    try:
        while True:
            import time

            time.sleep(0.5)
    except KeyboardInterrupt:
        svc.stop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())