#!/usr/bin/env python3
"""
BlueSix YouTube Audio Bridge
----------------------------
Local helper service for BlueSix_YouTube.lua (Roblox Wave / Executor Music HUD).
Uses yt-dlp + ffmpeg to convert YouTube videos to Roblox-compatible MP3 files
and writes them directly into the executor's Workspace cache folder.

Supports BOTH:
  1. Local HTTP API on http://127.0.0.1:17420
  2. Workspace File IPC (BlueSix/yt_bridge/) as automatic fallback if an executor blocks localhost HTTP.

Zero third-party Python dependencies required (Python 3 stdlib only).
"""

import argparse
import base64
import glob
import hashlib
import json
import os
import re
import secrets
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

VERSION = "1.5.0"
DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 17420
MAX_DURATION_SEC = int(os.environ.get("MAX_DURATION_SEC", "1800"))  # 30 minutes safety cap
MAX_CACHED_FILES = int(os.environ.get("MAX_CACHED_FILES", "60"))
CLOUD_CACHE_TTL_SEC = int(os.environ.get("CLOUD_CACHE_TTL_SEC", "180"))
VIDEO_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")
USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/131.0.0.0 Safari/537.36"
)


def log(msg: str) -> None:
    ts = time.strftime("%H:%M:%S")
    print(f"[{ts}] [BlueSix-YT] {msg}", flush=True)


def detect_ffmpeg_dir() -> str | None:
    found = shutil.which("ffmpeg")
    if found:
        return str(Path(found).parent)
    candidates = [
        r"F:\ffmpeg\bin",
        r"C:\ffmpeg\bin",
        r"C:\Program Files\ffmpeg\bin",
        os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Links"),
    ]
    for c in candidates:
        if os.path.isfile(os.path.join(c, "ffmpeg.exe")):
            return c
    return None


def detect_cloud_mode(cli_cloud: bool = False) -> bool:
    if cli_cloud:
        return True
    if os.environ.get("YT_CLOUD", "").lower() in ("1", "true", "yes"):
        return True
    if os.environ.get("PORT") or os.environ.get("SPACE_ID"):
        return True
    return False


def detect_ytdlp() -> str | None:
    found = shutil.which("yt-dlp")
    if found:
        return found
    py_dir = Path(sys.executable).parent
    for cand in (py_dir / "Scripts" / "yt-dlp.exe", py_dir / "yt-dlp"):
        if cand.is_file():
            return str(cand)
    return None


def detect_workspace_dir(cli_workspace: str | None = None) -> Path:
    if cli_workspace:
        return Path(cli_workspace)
    local_app = os.environ.get("LOCALAPPDATA", "")
    candidates = [
        Path(local_app) / "Wave" / "Workspace",
        Path(local_app) / "Synapse" / "workspace",
        Path(local_app) / "Solara" / "workspace",
        Path.cwd().parent.parent / "Workspace",
    ]
    for p in candidates:
        if p.exists() and p.is_dir():
            return p
    fallback = Path(local_app) / "Wave" / "Workspace"
    fallback.mkdir(parents=True, exist_ok=True)
    return fallback


def parse_video_id(raw: str) -> str | None:
    s = (raw or "").strip()
    if VIDEO_ID_RE.match(s):
        return s
    patterns = [
        r"(?:youtube\.com/watch\?(?:[^#]*&)?v=)([A-Za-z0-9_-]{11})",
        r"(?:youtu\.be/)([A-Za-z0-9_-]{11})",
        r"(?:youtube\.com/shorts/)([A-Za-z0-9_-]{11})",
        r"(?:youtube\.com/embed/)([A-Za-z0-9_-]{11})",
        r"(?:youtube\.com/live/)([A-Za-z0-9_-]{11})",
    ]
    for pat in patterns:
        m = re.search(pat, s)
        if m:
            return m.group(1)
    return None


def fmt_duration(sec: int | float | None) -> str:
    if not sec or sec <= 0:
        return ""
    s = int(sec)
    h, rem = divmod(s, 3600)
    m, sec_rem = divmod(rem, 60)
    if h > 0:
        return f"{h}:{m:02d}:{sec_rem:02d}"
    return f"{m}:{sec_rem:02d}"


def yt_innertube_search(query: str, limit: int = 10) -> list[dict]:
    payload = json.dumps(
        {
            "context": {
                "client": {
                    "clientName": "WEB",
                    "clientVersion": "2.20240529.01.00",
                    "hl": "en",
                    "gl": "US",
                }
            },
            "query": query,
        }
    ).encode("utf-8")

    req = urllib.request.Request(
        "https://www.youtube.com/youtubei/v1/search",
        data=payload,
        method="POST",
        headers={
            "Content-Type": "application/json; charset=utf-8",
            "User-Agent": USER_AGENT,
            "Accept-Language": "en-US,en;q=0.9,th;q=0.8",
        },
    )
    with urllib.request.urlopen(req, timeout=12) as resp:
        data = json.loads(resp.read().decode("utf-8", errors="replace"))

    results: list[dict] = []
    seen: set[str] = set()
    sections = (
        data.get("contents", {})
        .get("twoColumnSearchResultsRenderer", {})
        .get("primaryContents", {})
        .get("sectionListRenderer", {})
        .get("contents", [])
    )
    for sec in sections:
        items = sec.get("itemSectionRenderer", {}).get("contents", [])
        for it in items:
            vr = it.get("videoRenderer")
            if not vr:
                continue
            vid = vr.get("videoId")
            if not vid or not VIDEO_ID_RE.match(vid) or vid in seen:
                continue
            # Skip active livestreams (no lengthText)
            length_text = vr.get("lengthText", {}).get("simpleText", "")
            if not length_text:
                continue
            title_runs = vr.get("title", {}).get("runs", [])
            title = "".join(r.get("text", "") for r in title_runs) or vr.get("title", {}).get("simpleText", "")
            owner_runs = (
                vr.get("ownerText", {}).get("runs")
                or vr.get("longBylineText", {}).get("runs")
                or []
            )
            artist = "".join(r.get("text", "") for r in owner_runs) or "YouTube"
            seen.add(vid)
            results.append(
                {
                    "id": vid,
                    "title": title.strip() or f"YouTube ({vid})",
                    "artist": artist.strip() or "YouTube",
                    "duration": length_text.strip(),
                    "thumbUrl": f"https://i.ytimg.com/vi/{vid}/mqdefault.jpg",
                }
            )
            if len(results) >= limit:
                return results
    return results


def yt_oembed_info(video_id: str) -> dict:
    url = f"https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v={video_id}&format=json"
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            d = json.loads(resp.read().decode("utf-8", errors="replace"))
            return {
                "id": video_id,
                "title": (d.get("title") or f"YouTube ({video_id})").strip(),
                "artist": (d.get("author_name") or "YouTube").strip(),
                "duration": "",
                "thumbUrl": f"https://i.ytimg.com/vi/{video_id}/mqdefault.jpg",
            }
    except Exception:
        return {
            "id": video_id,
            "title": f"YouTube ({video_id})",
            "artist": "YouTube",
            "duration": "",
            "thumbUrl": f"https://i.ytimg.com/vi/{video_id}/mqdefault.jpg",
        }


class BridgeEngine:
    def __init__(
        self,
        workspace_dir: Path | None,
        folder_name: str = "BlueSix",
        cloud_mode: bool = False,
        cache_dir: Path | None = None,
    ) -> None:
        self.cloud_mode = cloud_mode
        self.workspace_dir = workspace_dir
        self.folder_name = folder_name
        self.api_key = (os.environ.get("YT_API_KEY") or "").strip()

        if cache_dir is not None:
            self.cache_dir = Path(cache_dir)
            self.ipc_dir = self.cache_dir / "_ipc"
        elif cloud_mode:
            env_cache = os.environ.get("CACHE_DIR")
            self.cache_dir = Path(env_cache) if env_cache else (Path(tempfile.gettempdir()) / "bluesix_yt_cache")
            self.ipc_dir = self.cache_dir / "_ipc"
        else:
            ws = workspace_dir if workspace_dir is not None else detect_workspace_dir()
            self.workspace_dir = ws
            self.cache_dir = ws / folder_name / "yt_cache"
            self.ipc_dir = ws / folder_name / "yt_bridge"

        self.cache_dir.mkdir(parents=True, exist_ok=True)
        if not self.cloud_mode:
            self.ipc_dir.mkdir(parents=True, exist_ok=True)

        self.cookies_file: str | None = None
        cookies_b64 = (os.environ.get("YT_COOKIES_B64") or "").strip()
        cookies_path_env = (os.environ.get("YT_COOKIES_FILE") or "").strip()
        if cookies_b64:
            try:
                raw_cookies = base64.b64decode(cookies_b64)
                dest_cookies = self.cache_dir / "_yt_cookies.txt"
                dest_cookies.write_bytes(raw_cookies)
                try:
                    os.chmod(dest_cookies, 0o600)
                except Exception:
                    pass
                self.cookies_file = str(dest_cookies)
            except Exception as exc:
                log(f"Failed to decode YT_COOKIES_B64: {exc}")
        elif cookies_path_env and os.path.isfile(cookies_path_env):
            self.cookies_file = cookies_path_env

        self.extractor_args = (os.environ.get("YT_EXTRACTOR_ARGS") or "").strip()
        self.proxy = (os.environ.get("YT_PROXY") or "").strip()

        self.ytdlp_path = detect_ytdlp()
        self.ffmpeg_dir = detect_ffmpeg_dir()
        self._locks_guard = threading.Lock()
        self._vid_locks: dict[str, threading.Lock] = {}
        self._jobs_guard = threading.Lock()
        self._jobs: dict[str, dict] = {}
        self.adguard_script = load_adguard_script()
        self.adguard_enabled = bool(self.adguard_script)
        web_root = (
            Path(os.environ.get("WEB_CACHE_DIR", str(Path(tempfile.gettempdir()) / "bluesix_web")))
            if self.cloud_mode
            else self.workspace_dir
        )
        self.webview = WebViewEngine(
            web_root,
            folder_name=folder_name,
            enabled=True,
            cloud_mode=self.cloud_mode,
            idle_close_sec=90.0 if self.cloud_mode else 300.0,
            adguard_script=self.adguard_script,
            adguard_enabled=self.adguard_enabled,
        )
        self.native_web = NativeWebViewEngine(
            self.workspace_dir if not self.cloud_mode else None,
            folder_name=folder_name,
            enabled=(not self.cloud_mode) and sys.platform == "win32",
            adguard_script=self.adguard_script,
            adguard_enabled=self.adguard_enabled,
        )

    def _set_job(self, video_id: str, **fields) -> dict:
        now = time.time()
        with self._jobs_guard:
            job = self._jobs.get(video_id)
            if job is None:
                job = {
                    "status": "idle",
                    "stage": "",
                    "started": now,
                    "updated": now,
                    "result": None,
                    "error": None,
                }
                self._jobs[video_id] = job
            job.update(fields)
            job["updated"] = now
            return dict(job)

    def _ytdlp_extra_args(self, use_cookies: bool = True) -> list[str]:
        extra: list[str] = []
        if use_cookies and self.cookies_file:
            extra.extend(["--cookies", self.cookies_file])
        if self.extractor_args:
            extra.extend(["--extractor-args", self.extractor_args])
        if self.proxy:
            extra.extend(["--proxy", self.proxy])
        return extra

    def _get_lock(self, video_id: str) -> threading.Lock:
        with self._locks_guard:
            lock = self._vid_locks.get(video_id)
            if lock is None:
                lock = threading.Lock()
                self._vid_locks[video_id] = lock
            return lock

    def rel_mp3(self, video_id: str) -> str:
        return f"{self.folder_name}/yt_cache/{video_id}.mp3"

    def rel_thumb(self, video_id: str) -> str:
        return f"{self.folder_name}/yt_cache/{video_id}.jpg"

    def ensure_thumb(self, video_id: str) -> str | None:
        dest = self.cache_dir / f"{video_id}.jpg"
        if dest.is_file() and dest.stat().st_size > 512:
            return self.rel_thumb(video_id)
        for variant in ("mqdefault.jpg", "hqdefault.jpg", "default.jpg"):
            url = f"https://i.ytimg.com/vi/{video_id}/{variant}"
            try:
                req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
                with urllib.request.urlopen(req, timeout=8) as resp:
                    raw = resp.read()
                if raw and len(raw) > 512:
                    tmp = dest.with_suffix(".jpg.tmp")
                    tmp.write_bytes(raw)
                    os.replace(tmp, dest)
                    return self.rel_thumb(video_id)
            except Exception:
                continue
        return None

    def cleanup_video(self, raw_id_or_url: str) -> dict:
        vid = parse_video_id(raw_id_or_url)
        if not vid:
            return {"ok": False, "deleted": False, "error": "Invalid YouTube URL or video ID"}
        if not self.cloud_mode:
            return {"ok": True, "id": vid, "deleted": False, "reason": "local mode keeps cache"}
        deleted_any = False
        lock = self._get_lock(vid)
        with lock:
            for ext in (".mp3", ".meta.json", ".jpg"):
                p = self.cache_dir / f"{vid}{ext}"
                if p.exists():
                    try:
                        p.unlink(missing_ok=True)
                        deleted_any = True
                    except Exception:
                        pass
            with self._jobs_guard:
                self._jobs.pop(vid, None)
        if deleted_any:
            log(f"Cleaned temp cloud files for {vid}")
        return {"ok": True, "id": vid, "deleted": deleted_any}

    def _prune_cache(self) -> None:
        try:
            now = time.time()
            if self.cloud_mode and CLOUD_CACHE_TTL_SEC > 0:
                for pat in ("*.mp3", "*.meta.json", "*.jpg"):
                    for p in self.cache_dir.glob(pat):
                        if p.name == "_yt_cookies.txt":
                            continue
                        try:
                            if (now - p.stat().st_mtime) > CLOUD_CACHE_TTL_SEC:
                                p.unlink(missing_ok=True)
                        except Exception:
                            pass
            mp3s = sorted(
                self.cache_dir.glob("*.mp3"),
                key=lambda p: p.stat().st_mtime,
                reverse=True,
            )
            for old in mp3s[MAX_CACHED_FILES:]:
                try:
                    old.unlink(missing_ok=True)
                except Exception:
                    pass
        except Exception:
            pass

    def search(self, query: str, limit: int = 10) -> dict:
        q = (query or "").strip()
        if not q:
            return {"ok": False, "error": "Empty search query", "results": []}
        limit = max(1, min(int(limit or 10), 15))
        try:
            results = yt_innertube_search(q, limit)
            if results:
                return {"ok": True, "results": results}
        except Exception as exc:
            log(f"InnerTube search failed ({exc}), trying yt-dlp fallback...")

        if not self.ytdlp_path:
            return {"ok": False, "error": "Search failed and yt-dlp not found", "results": []}
        try:
            cmd = [
                self.ytdlp_path,
                "--flat-playlist",
                "--no-warnings",
                *self._ytdlp_extra_args(),
                "-J",
                f"ytsearch{limit}:{q}",
            ]
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=20,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            )
            if proc.returncode != 0:
                return {"ok": False, "error": proc.stderr.strip()[:200] or "yt-dlp search error", "results": []}
            data = json.loads(proc.stdout)
            results = []
            for ent in data.get("entries") or []:
                vid = ent.get("id")
                if not vid or not VIDEO_ID_RE.match(vid):
                    continue
                if ent.get("live_status") == "is_live":
                    continue
                results.append(
                    {
                        "id": vid,
                        "title": (ent.get("title") or f"YouTube ({vid})").strip(),
                        "artist": (ent.get("channel") or ent.get("uploader") or "YouTube").strip(),
                        "duration": fmt_duration(ent.get("duration")),
                        "thumbUrl": f"https://i.ytimg.com/vi/{vid}/mqdefault.jpg",
                    }
                )
            return {"ok": True, "results": results}
        except Exception as exc:
            return {"ok": False, "error": str(exc), "results": []}

    def info(self, raw_id_or_url: str) -> dict:
        vid = parse_video_id(raw_id_or_url)
        if not vid:
            return {"ok": False, "error": "Invalid YouTube URL or video ID"}
        meta = yt_oembed_info(vid)
        thumb_rel = self.ensure_thumb(vid)
        meta["thumbRelPath"] = thumb_rel or ""
        meta["ok"] = True
        return meta

    def ensure_audio(self, raw_id_or_url: str) -> dict:
        vid = parse_video_id(raw_id_or_url)
        if not vid:
            return {"ok": False, "error": "Invalid YouTube URL or video ID"}

        mp3_path = self.cache_dir / f"{vid}.mp3"
        meta_path = self.cache_dir / f"{vid}.meta.json"
        lock = self._get_lock(vid)

        with lock:
            # 1. Serve cached MP3 immediately if present
            if mp3_path.is_file() and mp3_path.stat().st_size > 4096:
                try:
                    os.utime(mp3_path, None)
                except Exception:
                    pass
                meta = {}
                if meta_path.is_file():
                    try:
                        meta = json.loads(meta_path.read_text(encoding="utf-8"))
                    except Exception:
                        meta = {}
                if not meta.get("title"):
                    meta = yt_oembed_info(vid)
                thumb_rel = self.ensure_thumb(vid)
                res = {
                    "ok": True,
                    "cached": True,
                    "id": vid,
                    "title": meta.get("title", f"YouTube ({vid})"),
                    "artist": meta.get("artist", "YouTube"),
                    "duration": meta.get("duration", ""),
                    "relPath": self.rel_mp3(vid),
                    "thumbRelPath": thumb_rel or "",
                    "size": mp3_path.stat().st_size,
                }
                self._set_job(vid, status="ready", stage="ready", result=res, error=None)
                return res

            if not self.ytdlp_path:
                err_msg = "yt-dlp not found on system PATH"
                self._set_job(vid, status="error", stage="error", error=err_msg)
                return {"ok": False, "error": err_msg}
            if not self.ffmpeg_dir:
                err_msg = "ffmpeg not found on system PATH"
                self._set_job(vid, status="error", stage="error", error=err_msg)
                return {"ok": False, "error": err_msg}

            # 2. Download & transcode to MP3 via yt-dlp + ffmpeg
            t0 = time.perf_counter()
            log(f"Downloading audio for {vid} ...")
            self._set_job(vid, status="processing", stage="starting", started=time.time(), result=None, error=None)
            work_prefix = self.cache_dir / f"_dl_{vid}_{int(time.time() * 1000)}"
            out_tpl = str(work_prefix) + ".%(ext)s"
            yt_url = f"https://www.youtube.com/watch?v={vid}"

            # Fetch oEmbed metadata in parallel while yt-dlp runs
            meta_box: dict = {}
            def _fetch_meta() -> None:
                meta_box.update(yt_oembed_info(vid))
                self.ensure_thumb(vid)
            t_meta = threading.Thread(target=_fetch_meta, daemon=True)
            t_meta.start()

            def _build_dl_cmd(extra_override: list[str] | None = None, use_cookies: bool = True) -> list[str]:
                extra = self._ytdlp_extra_args(use_cookies=use_cookies)
                if extra_override:
                    # Remove default --extractor-args when retrying with fallback client
                    if "--extractor-args" in extra_override and "--extractor-args" in extra:
                        idx = extra.index("--extractor-args")
                        extra = extra[:idx] + extra[idx + 2 :]
                    extra = [*extra, *extra_override]
                return [
                    self.ytdlp_path,
                    "--no-playlist",
                    "--no-warnings",
                    "--no-progress",
                    "--socket-timeout",
                    "15",
                    "--retries",
                    "2",
                    "--fragment-retries",
                    "2",
                    *extra,
                    "--match-filter",
                    f"!is_live & duration < {MAX_DURATION_SEC}",
                    "-f",
                    "bestaudio[abr<=160][ext=m4a]/bestaudio[abr<=160]/bestaudio[ext=m4a]/bestaudio/best",
                    "-x",
                    "--audio-format",
                    "mp3",
                    "--postprocessor-args",
                    "ExtractAudio+ffmpeg_o:-c:a libmp3lame -b:a 128k -compression_level 9",
                    "--ffmpeg-location",
                    self.ffmpeg_dir,
                    "--print",
                    "after_move:%(title)s\t%(channel)s\t%(duration)s",
                    "-o",
                    out_tpl,
                    yt_url,
                ]

            if self.extractor_args:
                attempts: list[tuple[list[str] | None, int, str, bool]] = [
                    (None, 75, "downloading", True),
                ]
            elif self.cookies_file:
                attempts = [
                    (None, 75, "downloading (web)", True),
                    (["--extractor-args", "youtube:player_client=visionos,android_vr"], 45, "downloading (fast)", False),
                    (["--extractor-args", "youtube:player_client=tv_embedded,web_safari"], 45, "downloading (fallback)", True),
                ]
            else:
                attempts = [
                    (["--extractor-args", "youtube:player_client=visionos,android_vr"], 45, "downloading (fast)", False),
                    (None, 65, "downloading (web)", False),
                    (["--extractor-args", "youtube:player_client=tv_embedded,web_safari"], 45, "downloading (fallback)", False),
                ]

            proc = None
            produced_mp3 = Path(str(work_prefix) + ".mp3")
            err_txt = ""
            timed_out_last = False
            for att_idx, (extra_ov, att_timeout, stage_label, use_cookies) in enumerate(attempts):
                if att_idx > 0:
                    self._cleanup_prefix(work_prefix)
                self._set_job(vid, status="processing", stage=stage_label)
                timed_out_last = False
                try:
                    proc = subprocess.run(
                        _build_dl_cmd(extra_ov, use_cookies=use_cookies),
                        capture_output=True,
                        text=True,
                        encoding="utf-8",
                        errors="replace",
                        timeout=att_timeout,
                        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                    )
                except subprocess.TimeoutExpired:
                    self._cleanup_prefix(work_prefix)
                    proc = None
                    timed_out_last = True
                    if att_idx + 1 < len(attempts):
                        log(f"Attempt {att_idx + 1} timed out for {vid} ({stage_label}), trying next client...")
                        continue
                    err_msg = "Download timed out (video may be too long)"
                    self._set_job(vid, status="error", stage="error", error=err_msg)
                    return {"ok": False, "error": err_msg}
                except Exception as exc:
                    self._cleanup_prefix(work_prefix)
                    err_msg = f"yt-dlp execution failed: {exc}"
                    self._set_job(vid, status="error", stage="error", error=err_msg)
                    return {"ok": False, "error": err_msg}

                if proc.returncode == 0 and produced_mp3.is_file() and produced_mp3.stat().st_size >= 4096:
                    break
                err_txt = ((proc.stderr or "") + "\n" + (proc.stdout or "")).strip()
                if "does not pass filter" in err_txt:
                    break
                # Only retry with alternate player clients on format/challenge errors
                if att_idx + 1 < len(attempts) and (
                    "Requested format is not available" in err_txt
                    or "Sign in to confirm" in err_txt
                    or "not available on this app" in err_txt
                    or "HTTP Error 403" in err_txt
                ):
                    log(f"Retrying {vid} with alternate player client ({att_idx + 1}/{len(attempts) - 1})...")
                    continue
                break

            t_meta.join(timeout=5)
            if proc is None or proc.returncode != 0 or not produced_mp3.is_file() or produced_mp3.stat().st_size < 4096:
                if proc is not None:
                    err_txt = err_txt or ((proc.stderr or "") + "\n" + (proc.stdout or "")).strip()
                self._cleanup_prefix(work_prefix)
                if "does not pass filter" in err_txt or (
                    proc is not None and proc.returncode == 0 and not produced_mp3.is_file() and not glob.glob(str(work_prefix) + ".*")
                ):
                    err_msg = "Livestreams or videos over 30 min are not supported"
                    self._set_job(vid, status="error", stage="error", error=err_msg)
                    return {"ok": False, "error": err_msg}
                if timed_out_last:
                    err_msg = "Download timed out (video may be too long)"
                    self._set_job(vid, status="error", stage="error", error=err_msg)
                    return {"ok": False, "error": err_msg}
                log(f"Download failed for {vid}: {err_txt[:220]}")
                err_msg = err_txt[:200] or "Failed to convert YouTube audio"
                self._set_job(vid, status="error", stage="error", error=err_msg)
                return {"ok": False, "error": err_msg}

            # Atomic move into final cache file
            os.replace(produced_mp3, mp3_path)
            self._cleanup_prefix(work_prefix)

            title = meta_box.get("title") or f"YouTube ({vid})"
            artist = meta_box.get("artist") or "YouTube"
            duration = ""
            for line in reversed((proc.stdout or "").splitlines()):
                if "\t" in line:
                    parts = line.split("\t")
                    if len(parts) >= 3:
                        if parts[0] and parts[0] != "NA":
                            title = parts[0].strip()
                        if parts[1] and parts[1] != "NA":
                            artist = parts[1].strip()
                        if parts[2] and parts[2] != "NA":
                            try:
                                duration = fmt_duration(float(parts[2]))
                            except Exception:
                                pass
                    break

            meta_obj = {
                "id": vid,
                "title": title,
                "artist": artist,
                "duration": duration,
            }
            try:
                meta_path.write_text(json.dumps(meta_obj, ensure_ascii=False), encoding="utf-8")
            except Exception:
                pass

            thumb_rel = self.ensure_thumb(vid)
            self._prune_cache()
            elapsed = time.perf_counter() - t0
            size = mp3_path.stat().st_size
            log(f"Ready: {vid} ({size // 1024} KB in {elapsed:.1f}s) - {title}")
            res = {
                "ok": True,
                "cached": False,
                "id": vid,
                "title": title,
                "artist": artist,
                "duration": duration,
                "relPath": self.rel_mp3(vid),
                "thumbRelPath": thumb_rel or "",
                "size": size,
            }
            self._set_job(vid, status="ready", stage="ready", result=res, error=None)
            return res

    def get_job_status(self, raw_id_or_url: str) -> dict:
        vid = parse_video_id(raw_id_or_url)
        if not vid:
            return {"ok": False, "status": "error", "error": "Invalid YouTube URL or video ID"}
        mp3_path = self.cache_dir / f"{vid}.mp3"
        if mp3_path.is_file() and mp3_path.stat().st_size > 4096:
            res = self.ensure_audio(vid)
            res["status"] = "ready"
            return res
        with self._jobs_guard:
            job = dict(self._jobs.get(vid) or {})
        if not job:
            return {"ok": True, "status": "idle", "id": vid}
        status = job.get("status", "idle")
        started = float(job.get("started") or time.time())
        elapsed = max(0, int(time.time() - started))
        if status == "processing" and elapsed < 180:
            return {
                "ok": True,
                "status": "processing",
                "id": vid,
                "stage": job.get("stage") or "downloading",
                "elapsed": elapsed,
            }
        if status == "error":
            return {
                "ok": False,
                "status": "error",
                "id": vid,
                "error": job.get("error") or "Conversion failed",
            }
        return {"ok": True, "status": "idle", "id": vid}

    def start_prepare(self, raw_id_or_url: str) -> tuple[int, dict]:
        vid = parse_video_id(raw_id_or_url)
        if not vid:
            return 400, {"ok": False, "status": "error", "error": "Invalid YouTube URL or video ID"}
        mp3_path = self.cache_dir / f"{vid}.mp3"
        if mp3_path.is_file() and mp3_path.stat().st_size > 4096:
            res = self.ensure_audio(vid)
            res["status"] = "ready"
            return 200, res
        now = time.time()
        with self._jobs_guard:
            job = self._jobs.get(vid)
            if job and job.get("status") == "processing" and (now - float(job.get("started") or now)) < 180:
                elapsed = max(0, int(now - float(job.get("started") or now)))
                return 202, {
                    "ok": True,
                    "status": "processing",
                    "id": vid,
                    "stage": job.get("stage") or "downloading",
                    "elapsed": elapsed,
                }
            self._jobs[vid] = {
                "status": "processing",
                "stage": "starting",
                "started": now,
                "updated": now,
                "result": None,
                "error": None,
            }

        def _bg() -> None:
            try:
                self.ensure_audio(vid)
            except Exception as exc:
                self._set_job(vid, status="error", stage="error", error=str(exc)[:200])

        threading.Thread(target=_bg, daemon=True).start()
        return 202, {
            "ok": True,
            "status": "processing",
            "id": vid,
            "stage": "starting",
            "elapsed": 0,
        }

    def _cleanup_prefix(self, prefix: Path) -> None:
        for p in glob.glob(str(prefix) + ".*"):
            try:
                os.remove(p)
            except Exception:
                pass


def detect_browser_exe() -> str | None:
    candidates = [
        r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
        r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
    ]
    for c in candidates:
        if os.path.isfile(c):
            return c
    for name in ("msedge", "chrome", "google-chrome", "chromium", "chromium-browser"):
        found = shutil.which(name)
        if found:
            return found
    return None


class _MiniWSClient:
    """Minimal RFC 6455 loopback WebSocket client using Python stdlib sockets only."""

    def __init__(self, ws_url: str, timeout: float = 8.0) -> None:
        parsed = urllib.parse.urlparse(ws_url)
        host = parsed.hostname or "127.0.0.1"
        port = parsed.port or (443 if parsed.scheme == "wss" else 80)
        path = parsed.path or "/"
        if parsed.query:
            path += "?" + parsed.query

        self._sock = socket.create_connection((host, port), timeout=timeout)
        self._sock.settimeout(None)
        self._buf = bytearray()
        self._send_lock = threading.Lock()
        self._closed = False

        key = base64.b64encode(secrets.token_bytes(16)).decode("ascii")
        req = (
            f"GET {path} HTTP/1.1\r\n"
            f"Host: {host}:{port}\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            "Sec-WebSocket-Version: 13\r\n\r\n"
        ).encode("ascii")
        self._sock.sendall(req)

        while b"\r\n\r\n" not in self._buf:
            chunk = self._sock.recv(4096)
            if not chunk:
                raise ConnectionError("WebSocket handshake closed prematurely")
            self._buf.extend(chunk)
        sep = self._buf.index(b"\r\n\r\n")
        header = bytes(self._buf[:sep]).decode("latin-1", errors="replace")
        del self._buf[: sep + 4]
        if " 101 " not in header.splitlines()[0]:
            raise ConnectionError(f"WebSocket handshake failed: {header.splitlines()[0]}")

    def _read_exact(self, n: int) -> bytes:
        while len(self._buf) < n:
            chunk = self._sock.recv(max(4096, n - len(self._buf)))
            if not chunk:
                raise EOFError("WebSocket EOF")
            self._buf.extend(chunk)
        out = bytes(self._buf[:n])
        del self._buf[:n]
        return out

    def _send_frame(self, opcode: int, payload: bytes) -> None:
        if self._closed:
            return
        mask = secrets.token_bytes(4)
        length = len(payload)
        hdr = bytearray([0x80 | (opcode & 0x0F)])
        if length < 126:
            hdr.append(0x80 | length)
        elif length < 65536:
            hdr.append(0x80 | 126)
            hdr.extend(struct.pack("!H", length))
        else:
            hdr.append(0x80 | 127)
            hdr.extend(struct.pack("!Q", length))
        hdr.extend(mask)
        masked = bytes(b ^ mask[i & 3] for i, b in enumerate(payload))
        with self._send_lock:
            if not self._closed:
                self._sock.sendall(bytes(hdr) + masked)

    def send_text(self, text: str) -> None:
        self._send_frame(0x1, text.encode("utf-8"))

    def recv_message(self) -> str | None:
        parts: list[bytes] = []
        while not self._closed:
            try:
                b0, b1 = self._read_exact(2)
            except Exception:
                return None
            fin = (b0 & 0x80) != 0
            opcode = b0 & 0x0F
            masked = (b1 & 0x80) != 0
            length = b1 & 0x7F
            try:
                if length == 126:
                    length = struct.unpack("!H", self._read_exact(2))[0]
                elif length == 127:
                    length = struct.unpack("!Q", self._read_exact(8))[0]
                mask_key = self._read_exact(4) if masked else b""
                payload = self._read_exact(length) if length > 0 else b""
            except Exception:
                return None
            if masked:
                payload = bytes(b ^ mask_key[i & 3] for i, b in enumerate(payload))
            if opcode == 0x8:  # close
                return None
            if opcode == 0x9:  # ping -> pong
                try:
                    self._send_frame(0xA, payload)
                except Exception:
                    pass
                continue
            if opcode == 0xA:  # pong
                continue
            if opcode in (0x0, 0x1, 0x2):
                parts.append(payload)
                if fin:
                    return b"".join(parts).decode("utf-8", errors="replace")
        return None

    def close(self) -> None:
        self._closed = True
        try:
            self._sock.close()
        except Exception:
            pass


_WIN_VKEYS = {
    "Enter": (13, "\r"),
    "Backspace": (8, ""),
    "Escape": (27, ""),
    "Tab": (9, "\t"),
    "ArrowUp": (38, ""),
    "ArrowDown": (40, ""),
    "ArrowLeft": (37, ""),
    "ArrowRight": (39, ""),
    "Space": (32, " "),
}


def _kill_proc_tree(proc: subprocess.Popen | None) -> bool:
    if proc is None:
        return True
    killed_ok = False
    try:
        pid = int(proc.pid)
        if sys.platform == "win32":
            res = subprocess.run(
                ["taskkill", "/F", "/T", "/PID", str(pid)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                timeout=4,
            )
            killed_ok = (res.returncode == 0)
        else:
            try:
                os.killpg(os.getpgid(pid), signal.SIGKILL)
                killed_ok = True
            except Exception:
                proc.kill()
    except Exception:
        try:
            proc.kill()
        except Exception:
            pass
    try:
        proc.wait(timeout=2.0)
    except Exception:
        pass
    return killed_ok


def _kill_profile_orphans(profile_dir: Path | None) -> None:
    if not profile_dir:
        return
    prof_str = str(profile_dir)
    if sys.platform == "win32":
        esc = prof_str.replace("'", "''")
        ps_cmd = (
            "Get-CimInstance Win32_Process | "
            "Where-Object { ($_.Name -eq 'msedge.exe' -or $_.Name -eq 'chrome.exe') -and "
            f"$_.CommandLine -like '*{esc}*' }} | "
            "ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
        )
        try:
            subprocess.run(
                ["powershell", "-NoProfile", "-Command", ps_cmd],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                timeout=8,
            )
        except Exception:
            pass
    else:
        try:
            subprocess.run(
                ["pkill", "-9", "-f", prof_str],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=4,
            )
        except Exception:
            pass
    for lock_name in ("Lockfile", "SingletonLock", "SingletonCookie", "SingletonSocket"):
        lp = profile_dir / lock_name
        try:
            if lp.exists() or lp.is_symlink():
                lp.unlink(missing_ok=True)
        except Exception:
            pass


def load_adguard_script() -> str:
    candidates = [
        Path(__file__).resolve().parent / "yt_ad_guard_core.js",
        Path(r"C:\Users\maxs-\Downloads\script bluesix\yt-bridge\yt_ad_guard_core.js"),
    ]
    for p in candidates:
        try:
            if p.is_file() and p.stat().st_size > 200:
                return p.read_text(encoding="utf-8")
        except Exception:
            pass
    return ""


def _is_youtube_url(url: str) -> bool:
    try:
        host = (urllib.parse.urlparse(url).hostname or "").lower()
        return host == "youtube.com" or host.endswith(".youtube.com")
    except Exception:
        return False


class WebViewEngine:
    """Lazy headless Chromium CDP browser streaming JPEG frames into Roblox Workspace."""

    IDLE_CLOSE_SEC = 300.0
    RING_SIZE = 6

    def __init__(
        self,
        workspace_dir: Path | None,
        folder_name: str = "BlueSix",
        enabled: bool = True,
        cloud_mode: bool = False,
        idle_close_sec: float | None = None,
        adguard_script: str = "",
        adguard_enabled: bool = True,
    ) -> None:
        self.folder_name = folder_name
        self.cloud_mode = bool(cloud_mode)
        self.idle_close_sec = float(idle_close_sec if idle_close_sec is not None else self.IDLE_CLOSE_SEC)
        self.adguard_script = adguard_script or ""
        self.adguard_enabled = bool(adguard_enabled and self.adguard_script)
        self.enabled = bool(enabled and workspace_dir is not None)
        self.browser_exe = detect_browser_exe() if self.enabled else None
        self.available = bool(self.enabled and self.browser_exe)
        self.web_cache_dir = (workspace_dir / folder_name / "web_cache") if self.enabled else None
        self.profile_dir = (workspace_dir / folder_name / "web_profile") if self.enabled else None
        if self.available and self.profile_dir and self.profile_dir.exists():
            _kill_profile_orphans(self.profile_dir)

        self._lifecycle_lock = threading.Lock()
        self._state_lock = threading.Lock()
        self._proc: subprocess.Popen | None = None
        self._ws: _MiniWSClient | None = None
        self._cmd_id = 0
        self._pending: dict[int, tuple[threading.Event, dict]] = {}
        self._pending_lock = threading.Lock()

        self._seq = 0
        self._last_md5 = ""
        self._url = ""
        self._title = ""
        self._loading = False
        self._can_back = False
        self._can_fwd = False
        self._w = 800
        self._h = 480
        self._last_touch = 0.0
        self._last_capture_ts = 0.0
        self._capture_inflight = False
        self._owner_sid = ""
        self._last_good_url = ""
        self._starting = False
        self._last_error = ""
        self._nav_seq = 0
        self._stop_idle = threading.Event()
        if self.available:
            threading.Thread(target=self._idle_watcher, daemon=True).start()

    def _wlog(self, msg: str) -> None:
        log(msg)
        if not self.web_cache_dir:
            return
        try:
            self.web_cache_dir.mkdir(parents=True, exist_ok=True)
            lp = self.web_cache_dir / "webview.log"
            if lp.is_file() and lp.stat().st_size > 65536:
                lp.write_text("", encoding="utf-8")
            with lp.open("a", encoding="utf-8") as f:
                f.write(f"[{time.strftime('%H:%M:%S')}] {msg}\n")
        except Exception:
            pass

    def _idle_watcher(self) -> None:
        while not self._stop_idle.is_set():
            time.sleep(15)
            with self._state_lock:
                running = self._proc is not None and self._proc.poll() is None
                idle = (time.time() - self._last_touch) if self._last_touch > 0 else 0.0
            if running and idle > self.idle_close_sec:
                log("WebView idle timeout reached — closing headless browser to free RAM.")
                self.close()

    def _pick_free_port(self) -> int:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            s.bind(("127.0.0.1", 0))
            return s.getsockname()[1]

    def _clear_frames(self) -> None:
        if not self.web_cache_dir:
            return
        for p in self.web_cache_dir.glob("f_*.jpg"):
            try:
                p.unlink(missing_ok=True)
            except Exception:
                pass

    def _ensure_started(self, w: int | None = None, h: int | None = None, initial_url: str | None = None) -> bool:
        if not self.available or not self.browser_exe or not self.web_cache_dir or not self.profile_dir:
            return False
        self._last_touch = time.time()
        with self._lifecycle_lock:
            if self._proc is not None and self._proc.poll() is None and self._ws is not None and not self._ws._closed:
                return True
            saved_url = self._last_good_url
            self._close_locked()
            _kill_profile_orphans(self.profile_dir)
            if w and h:
                self._w = max(400, min(int(w), 1280))
                self._h = max(240, min(int(h), 800))
            self.web_cache_dir.mkdir(parents=True, exist_ok=True)
            self.profile_dir.mkdir(parents=True, exist_ok=True)
            self._clear_frames()
            self._seq = 0
            self._last_md5 = ""

            launch_url = initial_url if (initial_url and urllib.parse.urlparse(initial_url).scheme.lower() in ("http", "https")) else (saved_url if (saved_url and urllib.parse.urlparse(saved_url).scheme.lower() in ("http", "https")) else "about:blank")
            if launch_url != "about:blank":
                with self._state_lock:
                    self._url = launch_url
                    self._last_good_url = launch_url
                    self._loading = True

            port = self._pick_free_port()
            args = [
                self.browser_exe,
                "--headless=new",
                f"--remote-debugging-port={port}",
                "--remote-allow-origins=*",
                f"--user-data-dir={self.profile_dir}",
                "--no-first-run",
                "--no-default-browser-check",
                "--disable-extensions",
                "--disable-sync",
                "--disable-background-networking",
                "--disable-gpu",
                "--autoplay-policy=no-user-gesture-required",
                "--hide-scrollbars",
                f"--window-size={self._w},{self._h}",
                "--lang=th-TH",
            ]
            if sys.platform != "win32":
                args.extend([
                    "--no-sandbox",
                    "--disable-setuid-sandbox",
                    "--disable-dev-shm-usage",
                    "--renderer-process-limit=2",
                    "--js-flags=--max-old-space-size=192",
                ])
            args.append(launch_url)
            log(f"Starting WebView ({Path(self.browser_exe).name}, port {port}, {self._w}x{self._h})...")
            popen_kw = {
                "stdout": subprocess.DEVNULL,
                "stderr": subprocess.DEVNULL,
            }
            if sys.platform == "win32":
                popen_kw["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0)
            else:
                popen_kw["start_new_session"] = True
            self._proc = subprocess.Popen(args, **popen_kw)

            ws_url = None
            deadline = time.time() + 12.0
            while time.time() < deadline:
                if self._proc.poll() is not None:
                    log("WebView browser exited early.")
                    self._close_locked()
                    return False
                try:
                    with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=1.5) as r:
                        targets = json.loads(r.read().decode("utf-8", errors="replace"))
                    for t in targets:
                        if t.get("type") == "page" and t.get("webSocketDebuggerUrl"):
                            ws_url = t["webSocketDebuggerUrl"]
                            break
                    if ws_url:
                        break
                except Exception:
                    pass
                time.sleep(0.18)

            if not ws_url:
                log("WebView CDP endpoint did not become ready.")
                self._close_locked()
                return False

            try:
                self._ws = _MiniWSClient(ws_url, timeout=8.0)
            except Exception as exc:
                log(f"WebView WebSocket failed: {exc}")
                self._close_locked()
                return False

            threading.Thread(target=self._reader_loop, args=(self._ws,), daemon=True).start()

            self._cdp_call("Page.enable", {})
            self._cdp_call("Runtime.enable", {})
            self._cdp_call(
                "Emulation.setDeviceMetricsOverride",
                {"width": self._w, "height": self._h, "deviceScaleFactor": 1, "mobile": False},
            )
            self._cdp_call(
                "Emulation.setEmulatedMedia",
                {"features": [{"name": "prefers-color-scheme", "value": "dark"}]},
            )
            self._cdp_call(
                "Page.addScriptToEvaluateOnNewDocument",
                {
                    "source": (
                        "(function(){"
                        "window.open=function(u){if(u)location.href=String(u);return null;};"
                        "document.addEventListener('click',function(e){"
                        "var a=e.target&&e.target.closest?e.target.closest('a[target]'):null;"
                        "if(a&&a.getAttribute('target')==='_blank'){a.removeAttribute('target');}"
                        "},true);"
                        "})();"
                    )
                },
            )
            if self.adguard_enabled and self.adguard_script:
                self._cdp_call("Page.addScriptToEvaluateOnNewDocument", {"source": self.adguard_script})
                if _is_youtube_url(launch_url):
                    self._cdp_call("Runtime.evaluate", {"expression": self.adguard_script}, timeout=4.0)
            self._cdp_call(
                "Page.startScreencast",
                {
                    "format": "jpeg",
                    "quality": 78,
                    "maxWidth": self._w,
                    "maxHeight": self._h,
                    "everyNthFrame": 1,
                },
            )
            log("WebView ready.")
            return True

    def _cdp_send_nowait(self, method: str, params: dict | None = None) -> None:
        ws = self._ws
        if ws is None or ws._closed:
            return
        with self._pending_lock:
            self._cmd_id += 1
            cid = self._cmd_id
        payload = {"id": cid, "method": method, "params": params or {}}
        try:
            ws.send_text(json.dumps(payload))
        except Exception:
            pass

    def _cdp_call(self, method: str, params: dict | None = None, timeout: float = 8.0) -> dict | None:
        ws = self._ws
        if ws is None or ws._closed:
            return None
        ev = threading.Event()
        box: dict = {}
        with self._pending_lock:
            self._cmd_id += 1
            cid = self._cmd_id
            self._pending[cid] = (ev, box)
        try:
            ws.send_text(json.dumps({"id": cid, "method": method, "params": params or {}}))
        except Exception:
            with self._pending_lock:
                self._pending.pop(cid, None)
            return None
        ok = ev.wait(timeout=timeout)
        with self._pending_lock:
            self._pending.pop(cid, None)
        return box.get("msg") if ok else None

    def _store_frame(self, raw_jpeg: bytes, from_screencast: bool = False) -> None:
        if not self.web_cache_dir or len(raw_jpeg) < 256:
            return
        with self._state_lock:
            if self._url in ("", "about:blank"):
                return
            if from_screencast and self._loading and len(raw_jpeg) < 2600 and self._seq > 0:
                return
            digest = hashlib.md5(raw_jpeg).hexdigest()
            self._last_capture_ts = time.time()
            if digest == self._last_md5:
                return
            self._last_md5 = digest
            self._seq += 1
            seq = self._seq
        dest = self.web_cache_dir / f"f_{seq}.jpg"
        tmp = dest.with_suffix(".jpg.tmp")
        try:
            tmp.write_bytes(raw_jpeg)
            os.replace(tmp, dest)
        except Exception:
            return
        old = self.web_cache_dir / f"f_{seq - self.RING_SIZE}.jpg"
        if old.exists():
            try:
                old.unlink(missing_ok=True)
            except Exception:
                pass

    def _schedule_capture(self, delay: float = 0.0) -> None:
        def _job() -> None:
            if delay > 0:
                time.sleep(delay)
            with self._state_lock:
                if self._capture_inflight:
                    return
                if self._proc is None or self._proc.poll() is not None or self._ws is None or self._ws._closed:
                    return
                self._capture_inflight = True
            try:
                self._capture_fallback()
            finally:
                with self._state_lock:
                    self._capture_inflight = False

        threading.Thread(target=_job, daemon=True).start()

    def _refresh_meta_bg(self) -> None:
        def _job() -> None:
            hist = self._cdp_call("Page.getNavigationHistory", {}, timeout=3.0)
            if hist and isinstance(hist.get("result"), dict):
                r = hist["result"]
                idx = int(r.get("currentIndex") or 0)
                entries = r.get("entries") or []
                with self._state_lock:
                    self._can_back = idx > 0
                    self._can_fwd = idx + 1 < len(entries)
                    if 0 <= idx < len(entries):
                        ent = entries[idx]
                        self._url = str(ent.get("url") or self._url)
                        self._title = str(ent.get("title") or self._title)
            ev = self._cdp_call("Runtime.evaluate", {"expression": "document.title", "returnByValue": True}, timeout=2.5)
            if ev and isinstance(ev.get("result"), dict):
                val = (ev["result"].get("result") or {}).get("value")
                if isinstance(val, str) and val.strip():
                    with self._state_lock:
                        self._title = val.strip()

        threading.Thread(target=_job, daemon=True).start()

    def _reader_loop(self, ws: _MiniWSClient) -> None:
        while True:
            raw_txt = ws.recv_message()
            if raw_txt is None:
                break
            try:
                msg = json.loads(raw_txt)
            except Exception:
                continue
            cid = msg.get("id")
            if cid is not None:
                with self._pending_lock:
                    entry = self._pending.get(cid)
                if entry is not None:
                    ev, box = entry
                    box["msg"] = msg
                    ev.set()
                continue
            method = msg.get("method")
            params = msg.get("params") or {}
            if method == "Page.screencastFrame":
                sid = params.get("sessionId")
                if sid is not None:
                    self._cdp_send_nowait("Page.screencastFrameAck", {"sessionId": sid})
                b64 = params.get("data")
                if isinstance(b64, str) and b64:
                    try:
                        self._store_frame(base64.b64decode(b64), from_screencast=True)
                    except Exception:
                        pass
            elif method == "Page.frameNavigated":
                fr = params.get("frame") or {}
                if not fr.get("parentId"):
                    with self._state_lock:
                        self._url = str(fr.get("url") or self._url)
                        self._loading = True
            elif method == "Page.navigatedWithinDocument":
                with self._state_lock:
                    self._url = str(params.get("url") or self._url)
                self._refresh_meta_bg()
                self._schedule_capture(0.18)
            elif method == "Page.domContentEventFired":
                self._refresh_meta_bg()
                self._schedule_capture(0.18)
            elif method == "Page.loadEventFired":
                with self._state_lock:
                    self._loading = False
                self._refresh_meta_bg()
                self._schedule_capture(0.15)
                self._schedule_capture(0.75)

        # Wake any waiting callers if WS closed
        with self._pending_lock:
            for ev, _ in list(self._pending.values()):
                ev.set()

    def _capture_fallback(self) -> None:
        shot = self._cdp_call("Page.captureScreenshot", {"format": "jpeg", "quality": 78}, timeout=6.0)
        if shot and isinstance(shot.get("result"), dict):
            b64 = shot["result"].get("data")
            if isinstance(b64, str) and b64:
                try:
                    self._store_frame(base64.b64decode(b64))
                except Exception:
                    pass

    def _rel_frame(self, seq: int) -> str:
        return f"{self.folder_name}/web_cache/f_{seq}.jpg" if seq > 0 else ""

    def get_state(self, live: bool = False) -> dict:
        need_cap = False
        with self._state_lock:
            running = self._proc is not None and self._proc.poll() is None and self._ws is not None and not self._ws._closed
            seq = self._seq
            now = time.time()
            if running and self._url not in ("", "about:blank"):
                if live and (now - self._last_capture_ts) >= 0.45:
                    need_cap = True
                elif (not live) and (not self._loading) and seq == 0 and (now - self._last_capture_ts) >= 0.8:
                    need_cap = True
            res = {
                "ok": True,
                "available": self.available,
                "active": running,
                "starting": self._starting,
                "error": self._last_error,
                "seq": seq,
                "relPath": self._rel_frame(seq),
                "url": self._url,
                "title": self._title,
                "loading": self._loading,
                "canBack": self._can_back,
                "canFwd": self._can_fwd,
                "w": self._w,
                "h": self._h,
            }
        if need_cap:
            self._schedule_capture(0.0)
        return res

    def get_frame_bytes(self, seq: int | None = None) -> bytes | None:
        if not self.web_cache_dir:
            return None
        with self._state_lock:
            target = seq if (seq and seq > 0) else self._seq
        if target <= 0:
            return None
        p = self.web_cache_dir / f"f_{target}.jpg"
        if p.is_file():
            try:
                return p.read_bytes()
            except Exception:
                return None
        return None

    def _is_running(self) -> bool:
        with self._state_lock:
            return self._proc is not None and self._proc.poll() is None and self._ws is not None and not self._ws._closed

    def navigate(self, url: str, w: int | None = None, h: int | None = None, sid: str = "") -> dict:
        u = (url or "").strip()
        for _ in range(2):
            low = u.lower()
            if low.startswith(("http%3a", "https%3a")) or ("%3a%2f%2f" in low) or ("%253a" in low):
                u = urllib.parse.unquote(u).strip()
            else:
                break
        scheme = urllib.parse.urlparse(u).scheme.lower()
        if scheme not in ("http", "https"):
            self._wlog(f"/web/nav REJECTED raw={url!r} decoded={u!r}")
            return {"ok": False, "error": "Only http:// and https:// URLs are supported"}
        if not self.available:
            return {"ok": False, "error": "WebView browser unavailable"}
        with self._state_lock:
            self._nav_seq += 1
            my_nav = self._nav_seq
            self._last_good_url = u
            self._url = u
            self._loading = True
            self._starting = True
            self._last_error = ""
            self._last_touch = time.time()
            if sid:
                self._owner_sid = sid
        self._wlog(f"/web/nav url={u} size={w}x{h} sid={sid or '-'}")

        def _bg_nav() -> None:
            try:
                with self._state_lock:
                    if my_nav != self._nav_seq:
                        return
                was_running = self._is_running()
                if not self._ensure_started(w, h, initial_url=u):
                    with self._state_lock:
                        if my_nav == self._nav_seq:
                            self._last_error = "Failed to start Edge/Chrome headless"
                            self._starting = False
                            self._loading = False
                    self._wlog(f"nav failed: browser start failed for {u}")
                    return
                with self._state_lock:
                    if my_nav != self._nav_seq:
                        return
                    if sid:
                        self._owner_sid = sid
                    self._starting = False
                if was_running:
                    if w and h and (abs(int(w) - self._w) >= 8 or abs(int(h) - self._h) >= 8):
                        self.resize(w, h)
                    with self._state_lock:
                        self._url = u
                        self._loading = True
                    self._cdp_call("Page.navigate", {"url": u}, timeout=10.0)
                deadline = time.time() + 3.0
                while time.time() < deadline:
                    with self._state_lock:
                        if my_nav != self._nav_seq:
                            return
                        done = not self._loading
                        seq_now = self._seq
                    if done and seq_now > 0:
                        break
                    time.sleep(0.08)
                with self._state_lock:
                    if my_nav != self._nav_seq:
                        return
                self._capture_fallback()
                self._schedule_capture(0.6)
                self._refresh_meta_bg()
            except Exception as exc:
                with self._state_lock:
                    if my_nav == self._nav_seq:
                        self._last_error = str(exc)[:180]
                        self._starting = False
                        self._loading = False
                self._wlog(f"nav exception for {u}: {exc}")

        threading.Thread(target=_bg_nav, daemon=True).start()
        return self.get_state()

    def _run_or_start_bg(self, fn) -> dict:
        if self._is_running():
            return fn()
        with self._state_lock:
            self._starting = True
            self._last_error = ""
            self._last_touch = time.time()

        def _job() -> None:
            try:
                ok = self._ensure_started()
                with self._state_lock:
                    self._starting = False
                    if not ok:
                        self._last_error = "Failed to start Edge/Chrome headless"
                        return
                fn()
            except Exception as exc:
                with self._state_lock:
                    self._starting = False
                    self._last_error = str(exc)[:180]

        threading.Thread(target=_job, daemon=True).start()
        return self.get_state()

    def go_back(self) -> dict:
        def _do() -> dict:
            hist = self._cdp_call("Page.getNavigationHistory", {}, timeout=3.0)
            if hist and isinstance(hist.get("result"), dict):
                r = hist["result"]
                idx = int(r.get("currentIndex") or 0)
                entries = r.get("entries") or []
                if idx > 0:
                    self._cdp_call("Page.navigateToHistoryEntry", {"entryId": entries[idx - 1]["id"]}, timeout=5.0)
                    time.sleep(0.45)
                    self._capture_fallback()
                    self._schedule_capture(0.6)
                    self._refresh_meta_bg()
            return self.get_state()
        return self._run_or_start_bg(_do)

    def go_forward(self) -> dict:
        def _do() -> dict:
            hist = self._cdp_call("Page.getNavigationHistory", {}, timeout=3.0)
            if hist and isinstance(hist.get("result"), dict):
                r = hist["result"]
                idx = int(r.get("currentIndex") or 0)
                entries = r.get("entries") or []
                if idx + 1 < len(entries):
                    self._cdp_call("Page.navigateToHistoryEntry", {"entryId": entries[idx + 1]["id"]}, timeout=5.0)
                    time.sleep(0.45)
                    self._capture_fallback()
                    self._schedule_capture(0.6)
                    self._refresh_meta_bg()
            return self.get_state()
        return self._run_or_start_bg(_do)

    def reload(self) -> dict:
        def _do() -> dict:
            with self._state_lock:
                self._loading = True
            self._cdp_call("Page.reload", {}, timeout=6.0)
            time.sleep(0.45)
            self._capture_fallback()
            self._schedule_capture(0.6)
            return self.get_state()
        return self._run_or_start_bg(_do)

    def click(self, nx: float, ny: float, btn: str = "left") -> dict:
        def _do() -> dict:
            x = int(max(0.0, min(1.0, float(nx))) * self._w)
            y = int(max(0.0, min(1.0, float(ny))) * self._h)
            button = "right" if btn == "right" else "left"
            before_seq = self._seq
            self._cdp_call("Input.dispatchMouseEvent", {"type": "mouseMoved", "x": x, "y": y})
            self._cdp_call("Input.dispatchMouseEvent", {"type": "mousePressed", "x": x, "y": y, "button": button, "clickCount": 1})
            self._cdp_call("Input.dispatchMouseEvent", {"type": "mouseReleased", "x": x, "y": y, "button": button, "clickCount": 1})
            time.sleep(0.15)
            if self._seq == before_seq:
                self._capture_fallback()
            return self.get_state()
        return self._run_or_start_bg(_do)

    def scroll(self, nx: float, ny: float, dy: float) -> dict:
        def _do() -> dict:
            x = int(max(0.0, min(1.0, float(nx))) * self._w)
            y = int(max(0.0, min(1.0, float(ny))) * self._h)
            before_seq = self._seq
            self._cdp_call("Input.dispatchMouseEvent", {"type": "mouseWheel", "x": x, "y": y, "deltaX": 0, "deltaY": float(dy)})
            time.sleep(0.12)
            if self._seq == before_seq:
                self._capture_fallback()
            return self.get_state()
        return self._run_or_start_bg(_do)

    def type_text(self, text: str, press_enter: bool = False) -> dict:
        def _do() -> dict:
            before_seq = self._seq
            if text:
                self._cdp_call("Input.insertText", {"text": text})
            if press_enter:
                self._cdp_call(
                    "Input.dispatchKeyEvent",
                    {"type": "rawKeyDown", "windowsVirtualKeyCode": 13, "key": "Enter", "code": "Enter", "text": "\r"},
                )
                self._cdp_call(
                    "Input.dispatchKeyEvent",
                    {"type": "keyUp", "windowsVirtualKeyCode": 13, "key": "Enter", "code": "Enter"},
                )
            time.sleep(0.15)
            if self._seq == before_seq:
                self._capture_fallback()
            return self.get_state()
        return self._run_or_start_bg(_do)

    def press_key(self, key_name: str) -> dict:
        vk, txt = _WIN_VKEYS.get(key_name, (0, ""))
        if not vk:
            return {"ok": False, "error": f"Unsupported key: {key_name}"}
        def _do() -> dict:
            before_seq = self._seq
            down_p = {"type": "rawKeyDown", "windowsVirtualKeyCode": vk, "key": key_name, "code": key_name}
            if txt:
                down_p["text"] = txt
            self._cdp_call("Input.dispatchKeyEvent", down_p)
            self._cdp_call("Input.dispatchKeyEvent", {"type": "keyUp", "windowsVirtualKeyCode": vk, "key": key_name, "code": key_name})
            time.sleep(0.12)
            if self._seq == before_seq:
                self._capture_fallback()
            return self.get_state()
        return self._run_or_start_bg(_do)

    def resize(self, w: int, h: int) -> dict:
        def _do() -> dict:
            nw = max(400, min(int(w), 1280))
            nh = max(240, min(int(h), 800))
            self._w, self._h = nw, nh
            self._cdp_call("Page.stopScreencast", {}, timeout=3.0)
            self._cdp_call(
                "Emulation.setDeviceMetricsOverride",
                {"width": nw, "height": nh, "deviceScaleFactor": 1, "mobile": False},
            )
            self._cdp_call(
                "Page.startScreencast",
                {"format": "jpeg", "quality": 78, "maxWidth": nw, "maxHeight": nh, "everyNthFrame": 1},
            )
            time.sleep(0.12)
            self._capture_fallback()
            return self.get_state()
        return self._run_or_start_bg(_do)

    def _close_locked(self) -> None:
        ws = self._ws
        self._ws = None
        if ws is not None:
            try:
                ws.close()
            except Exception:
                pass
        proc = self._proc
        self._proc = None
        if not _kill_proc_tree(proc):
            _kill_profile_orphans(self.profile_dir)
        self._clear_frames()
        with self._state_lock:
            self._seq = 0
            self._last_md5 = ""
            self._url = ""
            self._title = ""
            self._loading = False
            self._can_back = False
            self._can_fwd = False
            self._owner_sid = ""
            self._starting = False
            self._last_error = ""

    def close(self, sid: str = "") -> dict:
        with self._lifecycle_lock:
            if sid and self._owner_sid and sid != self._owner_sid:
                self._wlog(f"/web/close ignored stale sid={sid} owner={self._owner_sid}")
                return {"ok": True, "closed": False, "reason": "stale session"}
            self._wlog(f"/web/close closing sid={sid or '-'}")
            if self._ws is not None and not self._ws._closed:
                try:
                    self._cdp_send_nowait("Page.stopScreencast", {})
                except Exception:
                    pass
            self._close_locked()
        return {"ok": True, "closed": True}


# ---------------------------------------------------------------------------
# Win32 Helpers & Native 60 FPS Hardware-Accelerated Chromium Overlay Engine
# ---------------------------------------------------------------------------
def _decode_nav_url(raw_url: str) -> str:
    u = (raw_url or "").strip()
    for _ in range(2):
        low = u.lower()
        if low.startswith(("http%3a", "https%3a")) or ("%3a%2f%2f" in low) or ("%253a" in low):
            u = urllib.parse.unquote(u).strip()
        else:
            break
    return u


def _enable_dpi_awareness() -> None:
    if sys.platform != "win32":
        return
    try:
        import ctypes
        user32 = ctypes.windll.user32
        user32.SetProcessDpiAwarenessContext.argtypes = [ctypes.c_void_p]
        user32.SetProcessDpiAwarenessContext.restype = ctypes.c_bool
        if user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4)):
            return
    except Exception:
        pass
    try:
        import ctypes
        ctypes.windll.shcore.SetProcessDpiAwareness(2)
        return
    except Exception:
        pass
    try:
        import ctypes
        ctypes.windll.user32.SetProcessDPIAware()
    except Exception:
        pass


_WIN32_READY = False
if sys.platform == "win32":
    try:
        import ctypes as _ct
        import ctypes.wintypes as _wt

        _user32 = _ct.windll.user32
        _gdi32 = _ct.windll.gdi32
        _dwmapi = _ct.windll.dwmapi

        _GWL_STYLE = -16
        _GWL_EXSTYLE = -20
        _WS_POPUP = 0x80000000
        _WS_CLIPCHILDREN = 0x02000000
        _WS_CLIPSIBLINGS = 0x04000000
        _WS_CAPTION = 0x00C00000
        _WS_THICKFRAME = 0x00040000
        _WS_MINIMIZEBOX = 0x00020000
        _WS_MAXIMIZEBOX = 0x00010000
        _WS_SYSMENU = 0x00080000
        _WS_BORDER = 0x00800000
        _WS_EX_TOOLWINDOW = 0x00000080
        _WS_EX_TOPMOST = 0x00000008
        _WS_EX_APPWINDOW = 0x00040000
        _WS_EX_WINDOWEDGE = 0x00000100
        _WS_EX_CLIENTEDGE = 0x00000200
        _HWND_TOPMOST = _wt.HWND(-1)
        _SWP_NOSIZE = 0x0001
        _SWP_NOMOVE = 0x0002
        _SWP_NOZORDER = 0x0004
        _SWP_NOACTIVATE = 0x0010
        _SWP_FRAMECHANGED = 0x0020
        _SW_HIDE = 0
        _SW_SHOWNOACTIVATE = 4
        _GW_OWNER = 4
        _DWMWA_NCRENDERING_POLICY = 2
        _DWMNCRP_DISABLED = 1
        _DWMWA_WINDOW_CORNER_PREFERENCE = 33
        _DWMWCP_DONOTROUND = 1

        _ENUM_PROC = _ct.WINFUNCTYPE(_wt.BOOL, _wt.HWND, _wt.LPARAM)
        _LONG_PTR = _ct.c_ssize_t

        _get_wlp = getattr(_user32, "GetWindowLongPtrW", _user32.GetWindowLongW)
        _set_wlp = getattr(_user32, "SetWindowLongPtrW", _user32.SetWindowLongW)
        _get_wlp.argtypes = [_wt.HWND, _ct.c_int]
        _get_wlp.restype = _LONG_PTR
        _set_wlp.argtypes = [_wt.HWND, _ct.c_int, _LONG_PTR]
        _set_wlp.restype = _LONG_PTR

        _user32.EnumWindows.argtypes = [_ENUM_PROC, _wt.LPARAM]
        _user32.EnumWindows.restype = _wt.BOOL
        _user32.IsWindow.argtypes = [_wt.HWND]
        _user32.IsWindow.restype = _wt.BOOL
        _user32.IsWindowVisible.argtypes = [_wt.HWND]
        _user32.IsWindowVisible.restype = _wt.BOOL
        _user32.IsIconic.argtypes = [_wt.HWND]
        _user32.IsIconic.restype = _wt.BOOL
        _user32.GetForegroundWindow.argtypes = []
        _user32.GetForegroundWindow.restype = _wt.HWND
        _user32.GetWindow.argtypes = [_wt.HWND, _wt.UINT]
        _user32.GetWindow.restype = _wt.HWND
        _user32.GetWindowThreadProcessId.argtypes = [_wt.HWND, _ct.POINTER(_wt.DWORD)]
        _user32.GetWindowThreadProcessId.restype = _wt.DWORD
        _user32.GetWindowTextW.argtypes = [_wt.HWND, _wt.LPWSTR, _ct.c_int]
        _user32.GetWindowTextW.restype = _ct.c_int
        _user32.GetClassNameW.argtypes = [_wt.HWND, _wt.LPWSTR, _ct.c_int]
        _user32.GetClassNameW.restype = _ct.c_int
        _user32.GetClientRect.argtypes = [_wt.HWND, _ct.POINTER(_wt.RECT)]
        _user32.GetClientRect.restype = _wt.BOOL
        _user32.GetWindowRect.argtypes = [_wt.HWND, _ct.POINTER(_wt.RECT)]
        _user32.GetWindowRect.restype = _wt.BOOL
        _user32.ClientToScreen.argtypes = [_wt.HWND, _ct.POINTER(_wt.POINT)]
        _user32.ClientToScreen.restype = _wt.BOOL
        _user32.SetWindowPos.argtypes = [_wt.HWND, _wt.HWND, _ct.c_int, _ct.c_int, _ct.c_int, _ct.c_int, _wt.UINT]
        _user32.SetWindowPos.restype = _wt.BOOL
        _user32.ShowWindow.argtypes = [_wt.HWND, _ct.c_int]
        _user32.ShowWindow.restype = _wt.BOOL
        _user32.SetWindowRgn.argtypes = [_wt.HWND, _wt.HRGN, _wt.BOOL]
        _user32.SetWindowRgn.restype = _ct.c_int
        _gdi32.CreateRoundRectRgn.argtypes = [_ct.c_int, _ct.c_int, _ct.c_int, _ct.c_int, _ct.c_int, _ct.c_int]
        _gdi32.CreateRoundRectRgn.restype = _wt.HRGN
        _gdi32.DeleteObject.argtypes = [_wt.HGDIOBJ]
        _gdi32.DeleteObject.restype = _wt.BOOL
        _WIN32_READY = True
    except Exception:
        _WIN32_READY = False


def _win_title(hwnd: int) -> str:
    buf = _ct.create_unicode_buffer(256)
    _user32.GetWindowTextW(hwnd, buf, 256)
    return buf.value


def _win_class(hwnd: int) -> str:
    buf = _ct.create_unicode_buffer(128)
    _user32.GetClassNameW(hwnd, buf, 128)
    return buf.value


def _win_pid(hwnd: int) -> int:
    pid = _wt.DWORD(0)
    _user32.GetWindowThreadProcessId(hwnd, _ct.byref(pid))
    return int(pid.value)


def _find_roblox_window() -> tuple[int, int, int, int, int, bool] | None:
    if not _WIN32_READY:
        return None
    matches: list[tuple[int, int, int, int, int, int, bool]] = []

    def _cb(hwnd, _lp) -> bool:
        h = int(hwnd)
        if not _user32.IsWindowVisible(h):
            return True
        if _win_title(h) != "Roblox":
            return True
        cls = _win_class(h)
        iconic = bool(_user32.IsIconic(h))
        crect = _wt.RECT()
        if not _user32.GetClientRect(h, _ct.byref(crect)):
            return True
        pt = _wt.POINT(0, 0)
        _user32.ClientToScreen(h, _ct.byref(pt))
        cw = int(crect.right - crect.left)
        ch = int(crect.bottom - crect.top)
        if (not iconic) and (cw < 200 or ch < 200):
            return True
        prio = 0 if cls == "WINDOWSCLIENT" else 1
        matches.append((prio, h, int(pt.x), int(pt.y), cw, ch, iconic))
        return True

    _user32.EnumWindows(_ENUM_PROC(_cb), 0)
    if not matches:
        return None
    matches.sort(key=lambda t: (t[0], -(t[4] * t[5])))
    _, h, cx, cy, cw, ch, iconic = matches[0]
    return (h, cx, cy, cw, ch, iconic)


def _list_chromium_hwnds() -> set[int]:
    if not _WIN32_READY:
        return set()
    out: set[int] = set()

    def _cb(hwnd, _lp) -> bool:
        h = int(hwnd)
        if _win_class(h) == "Chrome_WidgetWin_1" and not _user32.GetWindow(h, _GW_OWNER):
            out.add(h)
        return True

    _user32.EnumWindows(_ENUM_PROC(_cb), 0)
    return out


def _find_browser_hwnd(pid: int, existing: set[int]) -> int:
    if not _WIN32_READY:
        return 0
    pid_match: list[int] = []
    new_match: list[int] = []

    def _cb(hwnd, _lp) -> bool:
        h = int(hwnd)
        if not _user32.IsWindowVisible(h):
            return True
        if _user32.GetWindow(h, _GW_OWNER):
            return True
        if _win_class(h) != "Chrome_WidgetWin_1":
            return True
        wrect = _wt.RECT()
        if not _user32.GetWindowRect(h, _ct.byref(wrect)):
            return True
        if (wrect.right - wrect.left) < 100 or (wrect.bottom - wrect.top) < 100:
            return True
        if _win_pid(h) == pid:
            pid_match.append(h)
        elif h not in existing:
            new_match.append(h)
        return True

    _user32.EnumWindows(_ENUM_PROC(_cb), 0)
    if pid_match:
        return pid_match[0]
    if new_match:
        return new_match[0]
    return 0


class NativeWebViewEngine:
    """Hardware-accelerated borderless Chromium --app overlay synced to Roblox HUD rect."""

    IDLE_CLOSE_SEC = 300.0

    def __init__(
        self,
        workspace_dir: Path | None,
        folder_name: str = "BlueSix",
        enabled: bool = True,
        adguard_script: str = "",
        adguard_enabled: bool = True,
    ) -> None:
        self.folder_name = folder_name
        self.adguard_script = adguard_script or ""
        self.adguard_enabled = bool(adguard_enabled and self.adguard_script)
        self.enabled = bool(enabled and workspace_dir is not None and _WIN32_READY)
        self.browser_exe = detect_browser_exe() if self.enabled else None
        self.available = bool(self.enabled and self.browser_exe)
        self.web_cache_dir = (workspace_dir / folder_name / "web_cache") if self.enabled else None
        self.profile_dir = (workspace_dir / folder_name / "web_profile_native") if self.enabled else None
        if self.available and self.profile_dir and self.profile_dir.exists():
            _kill_profile_orphans(self.profile_dir)

        self._lifecycle_lock = threading.Lock()
        self._state_lock = threading.Lock()
        self._proc: subprocess.Popen | None = None
        self._ws: _MiniWSClient | None = None
        self._cmd_id = 0
        self._pending: dict[int, tuple[threading.Event, dict]] = {}
        self._pending_lock = threading.Lock()

        self._hwnd = 0
        self._pid = 0
        self._edge_pid = 0
        self._rx = 0.15
        self._ry = 0.20
        self._rw = 0.50
        self._rh = 0.50
        self._desired_visible = False
        self._actually_visible = False
        self._chrome_top = 0
        self._chrome_dx = 0
        self._chrome_measured = False
        self._chrome_remeasured = False
        self._last_applied: tuple[int, int, int, int, int, int] | None = None
        self._last_rgn_key: tuple[int, int, int, int] | None = None

        self._url = ""
        self._last_good_url = ""
        self._title = ""
        self._loading = False
        self._can_back = False
        self._can_fwd = False
        self._starting = False
        self._last_error = ""
        self._owner_sid = ""
        self._nav_seq = 0
        self._last_touch = 0.0
        self._stop_watcher = threading.Event()
        if self.available:
            threading.Thread(target=self._watcher_loop, daemon=True).start()

    def _nlog(self, msg: str) -> None:
        log(msg)
        if not self.web_cache_dir:
            return
        try:
            self.web_cache_dir.mkdir(parents=True, exist_ok=True)
            lp = self.web_cache_dir / "webview.log"
            if lp.is_file() and lp.stat().st_size > 65536:
                lp.write_text("", encoding="utf-8")
            with lp.open("a", encoding="utf-8") as f:
                f.write(f"[{time.strftime('%H:%M:%S')}] [native] {msg}\n")
        except Exception:
            pass

    def _pick_free_port(self) -> int:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            s.bind(("127.0.0.1", 0))
            return s.getsockname()[1]

    def _is_running(self) -> bool:
        with self._state_lock:
            if self._proc is None or self._proc.poll() is not None:
                return False
            if self._ws is None or self._ws._closed:
                return False
            return bool(self._hwnd and _user32.IsWindow(self._hwnd))

    def _cdp_call(self, method: str, params: dict | None = None, timeout: float = 6.0) -> dict | None:
        ws = self._ws
        if ws is None or ws._closed:
            return None
        ev = threading.Event()
        box: dict = {}
        with self._pending_lock:
            self._cmd_id += 1
            cid = self._cmd_id
            self._pending[cid] = (ev, box)
        try:
            ws.send_text(json.dumps({"id": cid, "method": method, "params": params or {}}))
        except Exception:
            with self._pending_lock:
                self._pending.pop(cid, None)
            return None
        ok = ev.wait(timeout=timeout)
        with self._pending_lock:
            self._pending.pop(cid, None)
        return box.get("msg") if ok else None

    def _refresh_meta_bg(self) -> None:
        def _job() -> None:
            hist = self._cdp_call("Page.getNavigationHistory", {}, timeout=3.0)
            if hist and isinstance(hist.get("result"), dict):
                r = hist["result"]
                idx = int(r.get("currentIndex") or 0)
                entries = r.get("entries") or []
                with self._state_lock:
                    self._can_back = idx > 0
                    self._can_fwd = idx + 1 < len(entries)
                    if 0 <= idx < len(entries):
                        ent = entries[idx]
                        u = str(ent.get("url") or "")
                        if u and u != "about:blank":
                            self._url = u
                        t = str(ent.get("title") or "")
                        if t:
                            self._title = t
            ev = self._cdp_call("Runtime.evaluate", {"expression": "document.title", "returnByValue": True}, timeout=2.5)
            if ev and isinstance(ev.get("result"), dict):
                val = (ev["result"].get("result") or {}).get("value")
                if isinstance(val, str) and val.strip():
                    with self._state_lock:
                        self._title = val.strip()

        threading.Thread(target=_job, daemon=True).start()

    def _measure_chrome_offsets(self, hwnd: int) -> bool:
        if not hwnd or not _user32.IsWindow(hwnd):
            return False
        ev = self._cdp_call(
            "Runtime.evaluate",
            {
                "expression": "JSON.stringify({iw:window.innerWidth,ih:window.innerHeight,dpr:window.devicePixelRatio||1})",
                "returnByValue": True,
            },
            timeout=2.5,
        )
        if not ev or not isinstance(ev.get("result"), dict):
            return False
        raw = (ev["result"].get("result") or {}).get("value")
        if not isinstance(raw, str):
            return False
        try:
            m = json.loads(raw)
            iw = float(m.get("iw") or 0)
            ih = float(m.get("ih") or 0)
            dpr = float(m.get("dpr") or 1.0)
        except Exception:
            return False
        if iw < 50 or ih < 50:
            return False
        wrect = _wt.RECT()
        if not _user32.GetWindowRect(hwnd, _ct.byref(wrect)):
            return False
        wr_w = float(wrect.right - wrect.left)
        wr_h = float(wrect.bottom - wrect.top)
        if wr_w < 50 or wr_h < 50:
            return False
        cdx = max(0, min(24, int(round((wr_w - iw * dpr) / 2.0))))
        cbot = cdx if (wr_h - ih * dpr) > cdx else 0
        ctop = max(0, min(96, int(round(wr_h - ih * dpr - cbot))))
        with self._state_lock:
            changed = (ctop != self._chrome_top) or (cdx != self._chrome_dx)
            self._chrome_top = ctop
            self._chrome_dx = cdx
            self._chrome_measured = True
        if changed:
            self._nlog(f"chrome offset measured: top={ctop} dx={cdx} (wr={int(wr_w)}x{int(wr_h)} inner={int(iw)}x{int(ih)} dpr={dpr:.2f})")
        return changed

    def _strip_window_chrome(self, hwnd: int, init_w: int, init_h: int) -> None:
        _user32.ShowWindow(hwnd, _SW_HIDE)
        style = _get_wlp(hwnd, _GWL_STYLE)
        style &= ~(_WS_CAPTION | _WS_THICKFRAME | _WS_MINIMIZEBOX | _WS_MAXIMIZEBOX | _WS_SYSMENU | _WS_BORDER)
        style |= (_WS_POPUP | _WS_CLIPCHILDREN | _WS_CLIPSIBLINGS)
        _set_wlp(hwnd, _GWL_STYLE, style)

        exstyle = _get_wlp(hwnd, _GWL_EXSTYLE)
        exstyle &= ~(_WS_EX_APPWINDOW | _WS_EX_WINDOWEDGE | _WS_EX_CLIENTEDGE)
        exstyle |= (_WS_EX_TOOLWINDOW | _WS_EX_TOPMOST)
        _set_wlp(hwnd, _GWL_EXSTYLE, exstyle)

        try:
            v_ncrp = _ct.c_int(_DWMNCRP_DISABLED)
            _dwmapi.DwmSetWindowAttribute(
                _wt.HWND(hwnd),
                _DWMWA_NCRENDERING_POLICY,
                _ct.byref(v_ncrp),
                _ct.sizeof(v_ncrp),
            )
        except Exception:
            pass
        try:
            v_corner = _ct.c_int(_DWMWCP_DONOTROUND)
            _dwmapi.DwmSetWindowAttribute(
                _wt.HWND(hwnd),
                _DWMWA_WINDOW_CORNER_PREFERENCE,
                _ct.byref(v_corner),
                _ct.sizeof(v_corner),
            )
        except Exception:
            pass
        _user32.SetWindowPos(
            hwnd,
            _HWND_TOPMOST,
            -32000,
            -32000,
            init_w,
            init_h,
            _SWP_NOACTIVATE | _SWP_FRAMECHANGED,
        )

    def _reader_loop(self, ws: _MiniWSClient) -> None:
        while True:
            raw_txt = ws.recv_message()
            if raw_txt is None:
                break
            try:
                msg = json.loads(raw_txt)
            except Exception:
                continue
            cid = msg.get("id")
            if cid is not None:
                with self._pending_lock:
                    entry = self._pending.get(cid)
                if entry is not None:
                    ev, box = entry
                    box["msg"] = msg
                    ev.set()
                continue
            method = msg.get("method")
            params = msg.get("params") or {}
            if method == "Page.frameNavigated":
                fr = params.get("frame") or {}
                if not fr.get("parentId"):
                    u = str(fr.get("url") or "")
                    with self._state_lock:
                        if u and u != "about:blank":
                            self._url = u
                        self._loading = True
            elif method == "Page.navigatedWithinDocument":
                u = str(params.get("url") or "")
                with self._state_lock:
                    if u and u != "about:blank":
                        self._url = u
                self._refresh_meta_bg()
            elif method == "Page.domContentEventFired":
                self._refresh_meta_bg()
            elif method == "Page.loadEventFired":
                with self._state_lock:
                    self._loading = False
                    should_remeasure = not self._chrome_remeasured
                    if should_remeasure:
                        self._chrome_remeasured = True
                    hwnd = self._hwnd
                self._refresh_meta_bg()
                if should_remeasure and hwnd:
                    def _rm(h: int = hwnd) -> None:
                        time.sleep(0.15)
                        if self._measure_chrome_offsets(h):
                            self._apply_window_geometry(force=True)
                    threading.Thread(target=_rm, daemon=True).start()

        with self._pending_lock:
            for ev, _ in list(self._pending.values()):
                ev.set()

    def _apply_window_geometry(self, force: bool = False) -> None:
        if not _WIN32_READY:
            return
        with self._state_lock:
            hwnd = self._hwnd
            edge_pid = self._edge_pid
            proc_pid = self._pid
            desired = self._desired_visible
            rx, ry, rw, rh = self._rx, self._ry, self._rw, self._rh
            ctop, cdx = self._chrome_top, self._chrome_dx
            was_vis = self._actually_visible
            last_applied = self._last_applied
            last_rgn = self._last_rgn_key

        if not hwnd or not _user32.IsWindow(hwnd):
            return

        rbx = _find_roblox_window()
        fg = int(_user32.GetForegroundWindow() or 0)
        fg_pid = _win_pid(fg) if fg else 0
        allowed_pids = {p for p in (edge_pid, proc_pid) if p > 0}
        fg_ok = bool(rbx and fg == rbx[0]) or (fg == hwnd) or (fg_pid in allowed_pids)
        should_show = bool(desired and rbx is not None and (not rbx[5]) and fg_ok)

        if not should_show:
            if was_vis or _user32.IsWindowVisible(hwnd):
                _user32.ShowWindow(hwnd, _SW_HIDE)
                with self._state_lock:
                    self._actually_visible = False
            return

        _, cx, cy, cw, ch, _ = rbx
        tw = max(200, int(round(rw * cw)))
        th = max(140, int(round(rh * ch)))
        tx = cx + int(round(rx * cw))
        ty = cy + int(round(ry * ch))
        cbot = cdx if ctop > 0 else 0
        wx = tx - cdx
        wy = ty - ctop
        ww = tw + cdx * 2
        wh = th + ctop + cbot

        cur_key = (wx, wy, ww, wh, ctop, cdx)
        rgn_key = (tw, th, ctop, cdx)
        size_changed = (rgn_key != last_rgn)
        rect_changed = (cur_key != last_applied)

        if force or size_changed:
            hrgn = _gdi32.CreateRoundRectRgn(cdx, ctop, cdx + tw + 1, ctop + th + 1, 22, 22)
            if hrgn:
                if _user32.SetWindowRgn(hwnd, hrgn, True) == 0:
                    _gdi32.DeleteObject(hrgn)
        if force or rect_changed or (not was_vis):
            flags = _SWP_NOACTIVATE | (_SWP_FRAMECHANGED if force else 0)
            if (not force) and last_applied and last_applied[2] == ww and last_applied[3] == wh:
                flags |= _SWP_NOSIZE
            _user32.SetWindowPos(hwnd, _HWND_TOPMOST, wx, wy, ww, wh, flags)
        if (not was_vis) or (not _user32.IsWindowVisible(hwnd)):
            _user32.ShowWindow(hwnd, _SW_SHOWNOACTIVATE)

        with self._state_lock:
            self._actually_visible = True
            self._last_applied = cur_key
            self._last_rgn_key = rgn_key

    def _watcher_loop(self) -> None:
        while not self._stop_watcher.is_set():
            with self._state_lock:
                running = bool(self._proc is not None and self._proc.poll() is None and self._hwnd)
                desired = self._desired_visible
                idle = (time.time() - self._last_touch) if self._last_touch > 0 else 0.0
            if running:
                try:
                    self._apply_window_geometry(force=False)
                except Exception:
                    pass
                if (not desired) and idle > self.IDLE_CLOSE_SEC:
                    self._nlog("Native WebView idle timeout — closing Edge overlay to free RAM.")
                    self.close()
                time.sleep(0.08)
            else:
                time.sleep(0.45)

    def _ensure_started(self, initial_url: str | None = None) -> bool:
        if not self.available or not self.browser_exe or not self.profile_dir:
            return False
        self._last_touch = time.time()
        with self._lifecycle_lock:
            if self._is_running():
                return True
            saved_url = self._last_good_url
            with self._state_lock:
                saved_desired = self._desired_visible
                saved_sid = self._owner_sid
                saved_starting = self._starting
                saved_rx, saved_ry, saved_rw, saved_rh = self._rx, self._ry, self._rw, self._rh
            self._close_locked()
            _kill_profile_orphans(self.profile_dir)
            with self._state_lock:
                self._desired_visible = saved_desired
                self._owner_sid = saved_sid
                self._starting = saved_starting
                self._rx, self._ry, self._rw, self._rh = saved_rx, saved_ry, saved_rw, saved_rh
            self.profile_dir.mkdir(parents=True, exist_ok=True)

            launch_url = (
                initial_url
                if (initial_url and urllib.parse.urlparse(initial_url).scheme.lower() in ("http", "https"))
                else (
                    saved_url
                    if (saved_url and urllib.parse.urlparse(saved_url).scheme.lower() in ("http", "https"))
                    else "https://www.google.com"
                )
            )
            with self._state_lock:
                self._url = launch_url
                self._last_good_url = launch_url
                self._loading = True
                rx, ry, rw, rh = self._rx, self._ry, self._rw, self._rh

            rbx = _find_roblox_window()
            if rbx:
                init_w = max(320, int(round(rw * rbx[3])))
                init_h = max(240, int(round(rh * rbx[4])))
            else:
                init_w, init_h = 800, 480

            port = self._pick_free_port()
            existing_hwnds = _list_chromium_hwnds()
            args = [
                self.browser_exe,
                f"--app={launch_url}",
                f"--remote-debugging-port={port}",
                "--remote-allow-origins=*",
                f"--user-data-dir={self.profile_dir}",
                "--no-first-run",
                "--no-default-browser-check",
                "--disable-extensions",
                "--disable-sync",
                "--disable-background-networking",
                "--disable-features=msEdgeSidebarV2,EdgeHubApp",
                "--autoplay-policy=no-user-gesture-required",
                "--window-position=-32000,-32000",
                f"--window-size={init_w},{init_h}",
                "--lang=th-TH",
            ]
            self._nlog(f"Starting native 60fps overlay ({Path(self.browser_exe).name}, port {port}, {init_w}x{init_h})...")
            self._proc = subprocess.Popen(
                args,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            self._pid = int(self._proc.pid)

            ws_url = None
            hwnd = 0
            deadline = time.time() + 12.0
            while time.time() < deadline:
                if self._proc.poll() is not None and not hwnd:
                    self._nlog("Native WebView browser exited early.")
                    self._close_locked()
                    return False
                if not ws_url:
                    try:
                        with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=1.2) as r:
                            targets = json.loads(r.read().decode("utf-8", errors="replace"))
                        for t in targets:
                            if t.get("type") == "page" and t.get("webSocketDebuggerUrl"):
                                ws_url = t["webSocketDebuggerUrl"]
                                break
                    except Exception:
                        pass
                if not hwnd:
                    hwnd = _find_browser_hwnd(self._pid, existing_hwnds)
                    if hwnd:
                        self._strip_window_chrome(hwnd, init_w, init_h)
                        with self._state_lock:
                            self._hwnd = hwnd
                            self._edge_pid = _win_pid(hwnd)
                if ws_url and hwnd:
                    break
                time.sleep(0.12)

            if not ws_url or not hwnd:
                self._nlog(f"Native WebView startup incomplete (ws={bool(ws_url)}, hwnd={hwnd}).")
                self._close_locked()
                return False

            try:
                self._ws = _MiniWSClient(ws_url, timeout=8.0)
            except Exception as exc:
                self._nlog(f"Native WebView WebSocket failed: {exc}")
                self._close_locked()
                return False

            threading.Thread(target=self._reader_loop, args=(self._ws,), daemon=True).start()
            self._cdp_call("Page.enable", {})
            self._cdp_call("Runtime.enable", {})
            self._cdp_call(
                "Emulation.setEmulatedMedia",
                {"features": [{"name": "prefers-color-scheme", "value": "dark"}]},
            )
            self._cdp_call(
                "Page.addScriptToEvaluateOnNewDocument",
                {
                    "source": (
                        "(function(){"
                        "window.open=function(u){if(u)location.href=String(u);return null;};"
                        "document.addEventListener('click',function(e){"
                        "var a=e.target&&e.target.closest?e.target.closest('a[target]'):null;"
                        "if(a&&a.getAttribute('target')==='_blank'){a.removeAttribute('target');}"
                        "},true);"
                        "})();"
                    )
                },
            )
            if self.adguard_enabled and self.adguard_script:
                self._cdp_call("Page.addScriptToEvaluateOnNewDocument", {"source": self.adguard_script})
                if _is_youtube_url(launch_url):
                    self._cdp_call("Runtime.evaluate", {"expression": self.adguard_script}, timeout=4.0)
            time.sleep(0.12)
            self._measure_chrome_offsets(hwnd)
            self._apply_window_geometry(force=True)
            self._refresh_meta_bg()
            self._nlog(f"Native WebView ready (hwnd={hwnd}, pid={self._edge_pid}).")
            return True

    def get_state(self) -> dict:
        rbx = _find_roblox_window() if _WIN32_READY else None
        fg = int(_user32.GetForegroundWindow() or 0) if _WIN32_READY else 0
        with self._state_lock:
            running = bool(self._proc is not None and self._proc.poll() is None and self._hwnd and _user32.IsWindow(self._hwnd))
            return {
                "ok": True,
                "available": self.available,
                "active": running,
                "starting": self._starting,
                "visible": self._actually_visible,
                "desiredVisible": self._desired_visible,
                "hwnd": self._hwnd,
                "chromeTop": self._chrome_top,
                "chromeDx": self._chrome_dx,
                "url": self._url,
                "title": self._title,
                "loading": self._loading,
                "canBack": self._can_back,
                "canFwd": self._can_fwd,
                "error": self._last_error,
                "rbxFound": rbx is not None,
                "rbxFg": bool(rbx and fg == rbx[0]),
            }

    def navigate(
        self,
        url: str,
        rx: float | None = None,
        ry: float | None = None,
        rw: float | None = None,
        rh: float | None = None,
        vis: bool = True,
        sid: str = "",
    ) -> dict:
        u = _decode_nav_url(url)
        scheme = urllib.parse.urlparse(u).scheme.lower()
        if scheme not in ("http", "https"):
            self._nlog(f"/web/native/nav REJECTED raw={url!r} decoded={u!r}")
            return {"ok": False, "error": "Only http:// and https:// URLs are supported"}
        if not self.available:
            return {"ok": False, "error": "Native WebView unavailable (Windows + Edge/Chrome required)"}
        with self._state_lock:
            self._nav_seq += 1
            my_nav = self._nav_seq
            self._last_good_url = u
            self._url = u
            self._loading = True
            self._starting = True
            self._last_error = ""
            self._last_touch = time.time()
            self._desired_visible = bool(vis)
            if rx is not None:
                self._rx = max(0.0, min(0.95, float(rx)))
            if ry is not None:
                self._ry = max(0.0, min(0.95, float(ry)))
            if rw is not None:
                self._rw = max(0.08, min(1.0, float(rw)))
            if rh is not None:
                self._rh = max(0.08, min(1.0, float(rh)))
            if sid:
                self._owner_sid = sid
        self._nlog(f"/web/native/nav url={u} vis={int(bool(vis))} sid={sid or '-'}")

        def _bg() -> None:
            try:
                with self._state_lock:
                    if my_nav != self._nav_seq:
                        return
                was_running = self._is_running()
                if not self._ensure_started(initial_url=u):
                    with self._state_lock:
                        if my_nav == self._nav_seq:
                            self._last_error = "Failed to start native Edge overlay"
                            self._starting = False
                            self._loading = False
                    return
                with self._state_lock:
                    if my_nav != self._nav_seq:
                        return
                    if sid:
                        self._owner_sid = sid
                    self._starting = False
                if was_running:
                    with self._state_lock:
                        self._url = u
                        self._loading = True
                    self._cdp_call("Page.navigate", {"url": u}, timeout=10.0)
                    self._apply_window_geometry(force=False)
                else:
                    self._apply_window_geometry(force=True)
            except Exception as exc:
                with self._state_lock:
                    if my_nav == self._nav_seq:
                        self._last_error = str(exc)[:180]
                        self._starting = False
                        self._loading = False
                self._nlog(f"native nav exception: {exc}")

        threading.Thread(target=_bg, daemon=True).start()
        return self.get_state()

    def sync(
        self,
        rx: float | None = None,
        ry: float | None = None,
        rw: float | None = None,
        rh: float | None = None,
        vis: bool | None = None,
        sid: str = "",
    ) -> dict:
        with self._state_lock:
            if sid and self._owner_sid and sid != self._owner_sid and vis is False:
                return {"ok": True, "ignored": "stale session"}
            if rx is not None:
                self._rx = max(0.0, min(0.95, float(rx)))
            if ry is not None:
                self._ry = max(0.0, min(0.95, float(ry)))
            if rw is not None:
                self._rw = max(0.08, min(1.0, float(rw)))
            if rh is not None:
                self._rh = max(0.08, min(1.0, float(rh)))
            if vis is not None:
                self._desired_visible = bool(vis)
            self._last_touch = time.time()
            running = bool(self._hwnd and _user32.IsWindow(self._hwnd))
        if running:
            self._apply_window_geometry(force=False)
        return {"ok": True, "active": running}

    def go_back(self) -> dict:
        def _do() -> None:
            hist = self._cdp_call("Page.getNavigationHistory", {}, timeout=3.0)
            if hist and isinstance(hist.get("result"), dict):
                r = hist["result"]
                idx = int(r.get("currentIndex") or 0)
                entries = r.get("entries") or []
                if idx > 0:
                    self._cdp_call("Page.navigateToHistoryEntry", {"entryId": entries[idx - 1]["id"]}, timeout=5.0)
                    self._refresh_meta_bg()
        if self._is_running():
            threading.Thread(target=_do, daemon=True).start()
        return self.get_state()

    def go_forward(self) -> dict:
        def _do() -> None:
            hist = self._cdp_call("Page.getNavigationHistory", {}, timeout=3.0)
            if hist and isinstance(hist.get("result"), dict):
                r = hist["result"]
                idx = int(r.get("currentIndex") or 0)
                entries = r.get("entries") or []
                if idx + 1 < len(entries):
                    self._cdp_call("Page.navigateToHistoryEntry", {"entryId": entries[idx + 1]["id"]}, timeout=5.0)
                    self._refresh_meta_bg()
        if self._is_running():
            threading.Thread(target=_do, daemon=True).start()
        return self.get_state()

    def reload(self) -> dict:
        if self._is_running():
            with self._state_lock:
                self._loading = True
            threading.Thread(target=lambda: self._cdp_call("Page.reload", {}, timeout=6.0), daemon=True).start()
        return self.get_state()

    def _close_locked(self) -> None:
        hwnd = self._hwnd
        if hwnd and _WIN32_READY and _user32.IsWindow(hwnd):
            try:
                _user32.ShowWindow(hwnd, _SW_HIDE)
            except Exception:
                pass
        ws = self._ws
        self._ws = None
        if ws is not None:
            try:
                ws.close()
            except Exception:
                pass
        proc = self._proc
        self._proc = None
        if not _kill_proc_tree(proc):
            _kill_profile_orphans(self.profile_dir)
        with self._state_lock:
            self._hwnd = 0
            self._pid = 0
            self._edge_pid = 0
            self._desired_visible = False
            self._actually_visible = False
            self._chrome_top = 0
            self._chrome_dx = 0
            self._chrome_measured = False
            self._chrome_remeasured = False
            self._last_applied = None
            self._last_rgn_key = None
            self._url = ""
            self._title = ""
            self._loading = False
            self._can_back = False
            self._can_fwd = False
            self._owner_sid = ""
            self._starting = False
            self._last_error = ""

    def close(self, sid: str = "") -> dict:
        with self._lifecycle_lock:
            if sid and self._owner_sid and sid != self._owner_sid:
                self._nlog(f"/web/native/close ignored stale sid={sid} owner={self._owner_sid}")
                return {"ok": True, "closed": False, "reason": "stale session"}
            self._nlog(f"/web/native/close closing sid={sid or '-'}")
            self._close_locked()
        return {"ok": True, "closed": True}


def start_file_ipc_loop(engine: BridgeEngine, port: int, stop_event: threading.Event) -> None:
    """Watches BlueSix/yt_bridge/ for req_*.json files (fallback when localhost HTTP is blocked)."""
    alive_file = engine.ipc_dir / "bridge_alive.json"
    last_hb = 0.0

    while not stop_event.is_set():
        now = time.time()
        if now - last_hb >= 2.5:
            last_hb = now
            try:
                payload = json.dumps(
                    {
                        "ok": True,
                        "ts": int(now),
                        "port": port,
                        "version": VERSION,
                        "ytdlp": bool(engine.ytdlp_path),
                        "ffmpeg": bool(engine.ffmpeg_dir),
                    }
                )
                tmp = alive_file.with_suffix(".json.tmp")
                tmp.write_text(payload, encoding="utf-8")
                os.replace(tmp, alive_file)
            except Exception:
                pass

        try:
            for req_path in list(engine.ipc_dir.glob("req_*.json")):
                # Rename atomically to claim it so it isn't processed twice
                claimed = req_path.with_suffix(".processing")
                try:
                    os.replace(req_path, claimed)
                except OSError:
                    continue
                # Strip .processing to recover uid
                uid = req_path.name[4:-5]
                def _worker(cpath: Path, req_uid: str) -> None:
                    res_path = engine.ipc_dir / f"res_{req_uid}.json"
                    try:
                        req_data = json.loads(cpath.read_text(encoding="utf-8-sig"))
                    except Exception:
                        req_data = {}
                    finally:
                        try:
                            cpath.unlink(missing_ok=True)
                        except Exception:
                            pass
                    action = req_data.get("action")
                    if action == "audio":
                        res = engine.ensure_audio(req_data.get("id", ""))
                    elif action == "search":
                        res = engine.search(req_data.get("query", ""), req_data.get("limit", 10))
                    elif action == "info":
                        res = engine.info(req_data.get("id", ""))
                    else:
                        res = {"ok": False, "error": f"Unknown action: {action}"}
                    tmp = res_path.with_suffix(".json.tmp")
                    tmp.write_text(json.dumps(res, ensure_ascii=False), encoding="utf-8")
                    os.replace(tmp, res_path)
                threading.Thread(target=_worker, args=(claimed, uid), daemon=True).start()
        except Exception:
            pass

        time.sleep(0.12)


def make_handler(engine: BridgeEngine):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format: str, *args) -> None:
            return  # silence default noisy stderr logs

        def _send_cors_headers(self) -> None:
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type, X-API-Key")

        def _safe_write(self, data: bytes) -> None:
            try:
                self.wfile.write(data)
            except (BrokenPipeError, ConnectionResetError):
                pass

        def _send_json(self, code: int, data: dict) -> None:
            body = json.dumps(data, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self._send_cors_headers()
            self.end_headers()
            self._safe_write(body)

        def _check_auth(self, qs: dict) -> bool:
            if not engine.api_key:
                return True
            hdr = (self.headers.get("X-API-Key") or "").strip()
            qkey = (qs.get("key") or [""])[0].strip()
            return hdr == engine.api_key or qkey == engine.api_key

        def do_OPTIONS(self) -> None:
            self.send_response(204)
            self._send_cors_headers()
            self.send_header("Content-Length", "0")
            self.end_headers()

        def do_HEAD(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            path = parsed.path.rstrip("/") or "/"
            if path in ("/", "/health"):
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self._send_cors_headers()
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            self.send_response(404)
            self._send_cors_headers()
            self.send_header("Content-Length", "0")
            self.end_headers()

        def do_GET(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)
            path = parsed.path.rstrip("/") or "/"

            if path in ("/", "/health"):
                self._send_json(
                    200,
                    {
                        "ok": True,
                        "service": "BlueSix-YT-Bridge",
                        "version": VERSION,
                        "mode": "cloud" if engine.cloud_mode else "local",
                        "ytdlp": bool(engine.ytdlp_path),
                        "ffmpeg": bool(engine.ffmpeg_dir),
                        "cookies": bool(engine.cookies_file),
                        "cloud_ttl": CLOUD_CACHE_TTL_SEC if engine.cloud_mode else 0,
                        "webview": bool(engine.webview and engine.webview.available),
                        "native_webview": bool(engine.native_web and engine.native_web.available),
                        "adguard": bool(engine.adguard_script),
                        "workspace": "" if engine.cloud_mode else str(engine.workspace_dir),
                    },
                )
                return

            if not self._check_auth(qs):
                self._send_json(401, {"ok": False, "error": "Unauthorized"})
                return

            if path == "/search":
                q = (qs.get("q") or [""])[0]
                limit = int((qs.get("limit") or ["10"])[0] or "10")
                res = engine.search(q, limit)
                self._send_json(200 if res.get("ok") else 400, res)
                return

            if path == "/info":
                raw = (qs.get("id") or qs.get("url") or [""])[0]
                res = engine.info(raw)
                self._send_json(200 if res.get("ok") else 400, res)
                return

            if path == "/prepare":
                raw = (qs.get("id") or qs.get("url") or [""])[0]
                code, res = engine.start_prepare(raw)
                self._send_json(code, res)
                return

            if path == "/status":
                raw = (qs.get("id") or qs.get("url") or [""])[0]
                res = engine.get_job_status(raw)
                self._send_json(200, res)
                return

            if path == "/audio":
                raw = (qs.get("id") or qs.get("url") or [""])[0]
                raw_mode = (qs.get("raw") or ["0"])[0].lower()
                res = engine.ensure_audio(raw)
                if not res.get("ok"):
                    self._send_json(400, res)
                    return
                if raw_mode in ("1", "b64"):
                    vid = res["id"]
                    mp3_path = engine.cache_dir / f"{vid}.mp3"
                    if not mp3_path.is_file():
                        self._send_json(404, {"ok": False, "error": "Cached MP3 missing"})
                        return
                    data = mp3_path.read_bytes()
                    if raw_mode == "b64":
                        b64_data = base64.b64encode(data)
                        self.send_response(200)
                        self.send_header("Content-Type", "text/plain; charset=ascii")
                        self.send_header("X-File-Size", str(len(data)))
                        self.send_header("Content-Length", str(len(b64_data)))
                        self.send_header("Cache-Control", "private, max-age=120")
                        self._send_cors_headers()
                        self.end_headers()
                        self._safe_write(b64_data)
                        return
                    self.send_response(200)
                    self.send_header("Content-Type", "audio/mpeg")
                    self.send_header("Content-Disposition", f'attachment; filename="{vid}.mp3"')
                    self.send_header("Content-Length", str(len(data)))
                    self.send_header("Cache-Control", "private, max-age=120")
                    self._send_cors_headers()
                    self.end_headers()
                    self._safe_write(data)
                    return
                self._send_json(200, res)
                return

            if path == "/ack":
                raw = (qs.get("id") or qs.get("url") or [""])[0]
                res = engine.cleanup_video(raw)
                self._send_json(200 if res.get("ok") else 400, res)
                return

            if path == "/thumb":
                raw = (qs.get("id") or qs.get("url") or [""])[0]
                vid = parse_video_id(raw)
                if not vid:
                    self._send_json(400, {"ok": False, "error": "Invalid video ID"})
                    return
                rel = engine.ensure_thumb(vid)
                if not rel:
                    self._send_json(404, {"ok": False, "error": "Thumbnail not found"})
                    return
                want_raw = (qs.get("raw") or ["0"])[0] == "1"
                if want_raw:
                    jpg_path = engine.cache_dir / f"{vid}.jpg"
                    data = jpg_path.read_bytes()
                    self.send_response(200)
                    self.send_header("Content-Type", "image/jpeg")
                    self.send_header("Content-Length", str(len(data)))
                    self.send_header("Cache-Control", "public, max-age=3600")
                    self._send_cors_headers()
                    self.end_headers()
                    self._safe_write(data)
                    return
                self._send_json(200, {"ok": True, "id": vid, "thumbRelPath": rel})
                return

            if path.startswith("/web/native/"):
                nwv = engine.native_web
                if not nwv or not nwv.available:
                    self._send_json(503, {"ok": False, "error": "Native WebView unavailable (Windows + Edge/Chrome required)"})
                    return
                if path == "/web/native/state":
                    self._send_json(200, nwv.get_state())
                    return
                if path == "/web/native/nav":
                    u = (qs.get("url") or [""])[0]
                    rx = float(qs["rx"][0]) if qs.get("rx") and qs["rx"][0] != "" else None
                    ry = float(qs["ry"][0]) if qs.get("ry") and qs["ry"][0] != "" else None
                    rw = float(qs["rw"][0]) if qs.get("rw") and qs["rw"][0] != "" else None
                    rh = float(qs["rh"][0]) if qs.get("rh") and qs["rh"][0] != "" else None
                    vis = (qs.get("vis") or ["1"])[0] not in ("0", "false", "no")
                    sid = (qs.get("sid") or [""])[0]
                    res = nwv.navigate(u, rx, ry, rw, rh, vis=vis, sid=sid)
                    self._send_json(200 if res.get("ok") else 400, res)
                    return
                if path == "/web/native/sync":
                    rx = float(qs["rx"][0]) if qs.get("rx") and qs["rx"][0] != "" else None
                    ry = float(qs["ry"][0]) if qs.get("ry") and qs["ry"][0] != "" else None
                    rw = float(qs["rw"][0]) if qs.get("rw") and qs["rw"][0] != "" else None
                    rh = float(qs["rh"][0]) if qs.get("rh") and qs["rh"][0] != "" else None
                    vis_raw = (qs.get("vis") or [None])[0]
                    vis = None if vis_raw is None else (vis_raw not in ("0", "false", "no"))
                    sid = (qs.get("sid") or [""])[0]
                    self._send_json(200, nwv.sync(rx, ry, rw, rh, vis=vis, sid=sid))
                    return
                if path == "/web/native/back":
                    self._send_json(200, nwv.go_back())
                    return
                if path == "/web/native/fwd":
                    self._send_json(200, nwv.go_forward())
                    return
                if path == "/web/native/reload":
                    self._send_json(200, nwv.reload())
                    return
                if path == "/web/native/close":
                    sid = (qs.get("sid") or [""])[0]
                    self._send_json(200, nwv.close(sid=sid))
                    return
                self._send_json(404, {"ok": False, "error": "Unknown /web/native endpoint"})
                return

            if path.startswith("/web/"):
                wv = engine.webview
                if not wv or not wv.available:
                    self._send_json(503, {"ok": False, "error": "WebView unavailable (local Windows Bridge with Edge/Chrome required)"})
                    return
                if path == "/web/state":
                    live_flag = (qs.get("live") or ["0"])[0] in ("1", "true", "yes")
                    self._send_json(200, wv.get_state(live=live_flag))
                    return
                if path == "/web/nav":
                    u = (qs.get("url") or [""])[0]
                    w = int((qs.get("w") or ["0"])[0] or "0") or None
                    h = int((qs.get("h") or ["0"])[0] or "0") or None
                    sid = (qs.get("sid") or [""])[0]
                    res = wv.navigate(u, w, h, sid=sid)
                    self._send_json(200 if res.get("ok") else 400, res)
                    return
                if path == "/web/back":
                    self._send_json(200, wv.go_back())
                    return
                if path == "/web/fwd":
                    self._send_json(200, wv.go_forward())
                    return
                if path == "/web/reload":
                    self._send_json(200, wv.reload())
                    return
                if path == "/web/click":
                    nx = float((qs.get("x") or ["0.5"])[0] or "0.5")
                    ny = float((qs.get("y") or ["0.5"])[0] or "0.5")
                    btn = (qs.get("btn") or ["left"])[0]
                    self._send_json(200, wv.click(nx, ny, btn))
                    return
                if path == "/web/scroll":
                    nx = float((qs.get("x") or ["0.5"])[0] or "0.5")
                    ny = float((qs.get("y") or ["0.5"])[0] or "0.5")
                    dy = float((qs.get("dy") or ["240"])[0] or "240")
                    self._send_json(200, wv.scroll(nx, ny, dy))
                    return
                if path == "/web/type":
                    txt = (qs.get("text") or [""])[0]
                    enter = (qs.get("enter") or ["0"])[0] in ("1", "true", "yes")
                    self._send_json(200, wv.type_text(txt, enter))
                    return
                if path == "/web/key":
                    k = (qs.get("key") or [""])[0]
                    res = wv.press_key(k)
                    self._send_json(200 if res.get("ok") else 400, res)
                    return
                if path == "/web/resize":
                    w = int((qs.get("w") or ["800"])[0] or "800")
                    h = int((qs.get("h") or ["480"])[0] or "480")
                    self._send_json(200, wv.resize(w, h))
                    return
                if path == "/web/frame":
                    seq_q = int((qs.get("seq") or ["0"])[0] or "0") or None
                    data = wv.get_frame_bytes(seq_q)
                    if not data:
                        self._send_json(404, {"ok": False, "error": "No frame yet"})
                        return
                    self.send_response(200)
                    self.send_header("Content-Type", "image/jpeg")
                    self.send_header("Content-Length", str(len(data)))
                    self.send_header("Cache-Control", "no-store")
                    self._send_cors_headers()
                    self.end_headers()
                    self._safe_write(data)
                    return
                if path == "/web/adguard":
                    en_raw = (qs.get("enabled") or [None])[0]
                    if en_raw is not None:
                        val = en_raw not in ("0", "false", "no")
                        engine.adguard_enabled = bool(val and engine.adguard_script)
                        if engine.webview:
                            engine.webview.adguard_enabled = engine.adguard_enabled
                        if engine.native_web:
                            engine.native_web.adguard_enabled = engine.adguard_enabled
                    self._send_json(
                        200,
                        {
                            "ok": True,
                            "enabled": engine.adguard_enabled,
                            "loaded": bool(engine.adguard_script),
                        },
                    )
                    return
                if path == "/web/close":
                    sid = (qs.get("sid") or [""])[0]
                    self._send_json(200, wv.close(sid=sid))
                    return
                self._send_json(404, {"ok": False, "error": "Unknown /web endpoint"})
                return

            self._send_json(404, {"ok": False, "error": "Not found"})

    return Handler


def already_running(host: str, port: int) -> bool:
    probe_host = "127.0.0.1" if host in ("0.0.0.0", "::", "") else host
    try:
        with urllib.request.urlopen(f"http://{probe_host}:{port}/health", timeout=1.5) as r:
            d = json.loads(r.read().decode("utf-8"))
            return d.get("service") == "BlueSix-YT-Bridge"
    except Exception:
        return False


def main() -> None:
    parser = argparse.ArgumentParser(description="BlueSix YouTube Audio Bridge")
    parser.add_argument("--host", default=None)
    parser.add_argument("--port", type=int, default=None)
    parser.add_argument("--workspace", default=None, help="Path to executor Workspace directory")
    parser.add_argument("--cache-dir", default=None, help="Custom cache directory")
    parser.add_argument("--cloud", action="store_true", help="Run in cloud HTTP-only mode")
    parser.add_argument("--no-ipc", action="store_true", help="Disable local File IPC loop")
    args = parser.parse_args()

    cloud_mode = detect_cloud_mode(args.cloud)
    if not cloud_mode:
        _enable_dpi_awareness()
    host = args.host or ("0.0.0.0" if cloud_mode else os.environ.get("HOST", DEFAULT_HOST))
    if args.port is not None:
        port = args.port
    else:
        env_port = os.environ.get("PORT")
        port = int(env_port) if env_port else (7860 if os.environ.get("SPACE_ID") else DEFAULT_PORT)

    if not cloud_mode and already_running(host, port):
        log(f"Bridge is already running at http://{host}:{port} - exiting duplicate instance.")
        return

    ws = None if cloud_mode else detect_workspace_dir(args.workspace)
    cache_dir = Path(args.cache_dir) if args.cache_dir else None
    engine = BridgeEngine(ws, cloud_mode=cloud_mode, cache_dir=cache_dir)
    log(f"Version {VERSION} ({'cloud' if cloud_mode else 'local'} mode)")
    if not cloud_mode:
        log(f"Workspace : {ws}")
    log(f"Cache Dir : {engine.cache_dir}")
    log(f"yt-dlp    : {engine.ytdlp_path or 'MISSING!'}")
    log(f"ffmpeg    : {engine.ffmpeg_dir or 'MISSING!'}")
    log(f"Cookies   : {'loaded' if engine.cookies_file else 'none'}")
    log(f"WebView   : {'available' if (engine.webview and engine.webview.available) else 'disabled'}")
    log(f"NativeWV  : {'available' if (engine.native_web and engine.native_web.available) else 'disabled'}")
    log(f"AdGuard   : {'loaded (' + str(len(engine.adguard_script)) + ' bytes)' if engine.adguard_script else 'missing'}")
    log(f"Auth Key  : {'enabled' if engine.api_key else 'disabled'}")

    stop_event = threading.Event()
    use_ipc = (not cloud_mode) and (not args.no_ipc)
    if use_ipc:
        ipc_thread = threading.Thread(
            target=start_file_ipc_loop, args=(engine, port, stop_event), daemon=True
        )
        ipc_thread.start()

    server = ThreadingHTTPServer((host, port), make_handler(engine))
    ipc_note = " (+ File IPC active)" if use_ipc else " (HTTP only)"
    log(f"Listening on http://{host}:{port}{ipc_note}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        log("Shutting down...")
    finally:
        stop_event.set()
        try:
            engine.webview._stop_idle.set()
            engine.webview.close()
        except Exception:
            pass
        try:
            engine.native_web._stop_watcher.set()
            engine.native_web.close()
        except Exception:
            pass
        server.server_close()


if __name__ == "__main__":
    main()
