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
import json
import os
import re
import shutil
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

VERSION = "1.2.2"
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
        server.server_close()


if __name__ == "__main__":
    main()
