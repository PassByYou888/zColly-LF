# -*- coding: utf-8 -*-
"""zColly-LF engine: runs the compiled Go colly worker per job in an isolated process."""

from __future__ import annotations

import hashlib
import json
import os
import subprocess
import threading
import time
import uuid
from typing import Any, Dict

from . import __version__, config, proto, rules


class CollyEngine:
    def __init__(self, cfg: Dict[str, Any], logger=None) -> None:
        self.cfg = cfg
        self.root = cfg.get("root") or config._find_root()
        self.spool_dir = cfg.get("spool_dir") or os.path.join(self.root, "spool")
        os.makedirs(self.spool_dir, exist_ok=True)
        self.log = logger or (lambda msg: print(msg, flush=True))
        self.started_at = time.time()
        self._stats_lock = threading.Lock()
        self._job_seq = 0
        self._jobs_total = 0
        self._jobs_ok = 0
        self._jobs_failed = 0
        self._active = 0
        self._sem = threading.BoundedSemaphore(max(1, int(cfg.get("max_parallel", 3))))
        self._worker = ""
        self._worker_lock = threading.Lock()
        self._backend_ver = ""
        self._clean_old_spool()

    def _clean_old_spool(self) -> None:
        try:
            cutoff = time.time() - 24 * 3600
            for name in os.listdir(self.spool_dir):
                p = os.path.join(self.spool_dir, name)
                try:
                    if os.path.isfile(p) and os.path.getmtime(p) < cutoff:
                        os.remove(p)
                except Exception:  # noqa: BLE001
                    pass
        except Exception:  # noqa: BLE001
            pass

    def _worker_exe(self) -> str:
        with self._worker_lock:
            if not self._worker:
                self._worker = config.find_worker_exe(self.cfg)
            return self._worker

    def _backend_version(self) -> str:
        if self._backend_ver:
            return self._backend_ver
        go_mod = os.path.join(self.root, "src", "go", "collyworker", "go.mod")
        try:
            with open(go_mod, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line.startswith("github.com/gocolly/colly/v2 "):
                        self._backend_ver = line.split()[-1]
                        return self._backend_ver
        except Exception:  # noqa: BLE001
            pass
        self._backend_ver = "unknown"
        return self._backend_ver

    def _next_job_id(self) -> str:
        with self._stats_lock:
            self._job_seq += 1
            return "j%06d_%s" % (self._job_seq, uuid.uuid4().hex[:8])

    def _make_blob(self, data: bytes, suffix: str, mime: str) -> Dict[str, Any]:
        name = "blob_%s%s" % (uuid.uuid4().hex[:12], suffix)
        path = os.path.join(self.spool_dir, name)
        with open(path, "wb") as f:
            f.write(data)
        return {"path": path, "name": name, "size": len(data), "sha256": hashlib.sha256(data).hexdigest(), "mime": mime}

    # ------------------------------------------------------------ public API
    def info(self) -> Dict[str, Any]:
        exe = self._worker_exe()
        return {
            "service": "zColly-LF",
            "version": __version__,
            "app": self.cfg.get("app") or config.SERVICE_APP_NAME,
            "endpoint": self.cfg.get("endpoint") or config.DEFAULT_ENDPOINT,
            "backend": "gocolly/colly",
            "backend_version": self._backend_version(),
            "worker_exe": exe,
            "worker_available": bool(exe),
            "apis": list(config.ALL_APIS),
            "modes": ["fetch", "crawl", "extract", "links", "audit", "robots", "sitemap", "contacts"],
            "max_parallel": int(self.cfg.get("max_parallel", 3)),
            "spool_dir": self.spool_dir,
        }

    def health(self) -> Dict[str, Any]:
        with self._stats_lock:
            active, total, ok, failed = self._active, self._jobs_total, self._jobs_ok, self._jobs_failed
        exe = self._worker_exe()
        return {
            "status": "ready" if exe else "degraded",
            "backend_ready": bool(exe),
            "active_jobs": active,
            "jobs_total": total,
            "jobs_ok": ok,
            "jobs_failed": failed,
            "uptime_s": round(time.time() - self.started_at, 1),
        }

    def ping(self) -> Dict[str, Any]:
        return {"pong": True, "service": "zColly-LF", "version": __version__}

    def fetch(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("fetch", params)

    def crawl(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("crawl", params)

    def extract(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("extract", params)

    def links(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("links", params)

    def audit(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("audit", params)

    def robots(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("robots", params)

    def sitemap(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("sitemap", params)

    def contacts(self, params: Dict[str, Any]) -> Dict[str, Any]:
        return self._run("contacts", params)

    # ----------------------------------------------------------- job runner
    def _run(self, mode: str, params: Dict[str, Any]) -> Dict[str, Any]:
        exe = self._worker_exe()
        if not exe:
            raise proto.ProtocolError(proto.E_BACKEND_UNAVAILABLE, "colly worker executable not found; build src/go/collyworker or set COLLY_LF_WORKER")
        if not isinstance(params, dict):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "params must be an object")
        req = rules.build_worker_request(mode, params, self.cfg)
        job_id = self._next_job_id()
        job_dir = os.path.join(self.spool_dir, job_id)
        os.makedirs(job_dir, exist_ok=True)
        with open(os.path.join(job_dir, "job.json"), "w", encoding="utf-8") as f:
            json.dump(req, f, ensure_ascii=False)
        timeout_s = float(self.cfg.get("job_timeout_s", 150))
        acquired = self._sem.acquire(timeout=30.0)
        if not acquired:
            raise proto.ProtocolError(proto.E_BUSY, "too many concurrent colly jobs")
        with self._stats_lock:
            self._active += 1
            self._jobs_total += 1
        started = time.perf_counter()
        try:
            payload = json.dumps(req, ensure_ascii=False).encode("utf-8")
            env = dict(os.environ)
            env["PYTHONIOENCODING"] = "utf-8"
            try:
                r = subprocess.run([exe], input=payload, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   timeout=timeout_s, env=env)
            except subprocess.TimeoutExpired:
                with self._stats_lock:
                    self._jobs_failed += 1
                raise proto.ProtocolError(proto.E_JOB_TIMEOUT, "colly job timed out after %.0fs" % timeout_s)
            out = r.stdout.decode("utf-8", "replace").strip()
            err = r.stderr.decode("utf-8", "replace").strip()
            if r.returncode != 0 or not out:
                with self._stats_lock:
                    self._jobs_failed += 1
                raise proto.ProtocolError(proto.E_JOB_FAILED, "colly worker failed (exit %s)" % r.returncode, (err + "\n" + out).strip())
            try:
                data = json.loads(out)
            except Exception as exc:  # noqa: BLE001
                with self._stats_lock:
                    self._jobs_failed += 1
                raise proto.ProtocolError(proto.E_JOB_FAILED, "colly worker returned invalid JSON: %s" % exc, out[-800:])
            if not isinstance(data, dict):
                with self._stats_lock:
                    self._jobs_failed += 1
                raise proto.ProtocolError(proto.E_JOB_FAILED, "colly worker returned a non-object JSON result")
            if data.get("ok") is False:
                with self._stats_lock:
                    self._jobs_failed += 1
                raise proto.ProtocolError(proto.E_JOB_FAILED, str(data.get("error") or "colly job failed"))
            with self._stats_lock:
                self._jobs_ok += 1
            data["job_id"] = job_id
            data["mode"] = mode
            data["backend"] = "gocolly/colly"
            data["wall_ms"] = round((time.perf_counter() - started) * 1000.0, 1)
            return self._apply_blob(data, params, req)
        finally:
            with self._stats_lock:
                self._active -= 1
            self._sem.release()

    def _apply_blob(self, data: Dict[str, Any], params: Dict[str, Any], req: Dict[str, Any]) -> Dict[str, Any]:
        if not params.get("save_blob"):
            return data
        fmt = str(params.get("blob_format") or "json").lower()
        if fmt not in ("json", "text"):
            raise proto.ProtocolError(proto.E_BAD_REQUEST, "blob_format must be json or text")
        suffix, mime = ".json", "application/json"
        payload: bytes
        if fmt == "text":
            raw = None
            if isinstance(data.get("text"), str):
                raw = data["text"]
            elif isinstance(data.get("xml"), str):
                raw = data["xml"]
                suffix, mime = ".xml", "application/xml"
            elif isinstance(data.get("content"), str):
                raw = data["content"]
                suffix, mime = ".txt", "text/plain"
            if raw is None:
                raw = json.dumps(data, ensure_ascii=False, indent=2)
            payload = raw.encode("utf-8")
            if suffix == ".json":
                suffix, mime = ".txt", "text/plain"
        else:
            payload = json.dumps(data, ensure_ascii=False, indent=2).encode("utf-8")
        data["blob"] = self._make_blob(payload, suffix, mime)
        return data