#!/usr/bin/env python3
"""Serve the built documentation with a local-only annotation interface."""

import argparse
import json
import mimetypes
import os
import re
import shutil
import subprocess
import tempfile
import threading
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit
from uuid import uuid4

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
DOCS = ROOT / "docs"
ASSETS = ROOT / ".agents" / "skills" / "artifact-review"
NOTES = ROOT / ".agents" / "skills" / "artifact-review" / "review-data" / "notes.json"
HOST = "127.0.0.1"
PORT = 8765
MAX_BODY = 1024 * 1024
NOTES_LOCK = threading.Lock()
INJECTION = b'<link rel="stylesheet" href="/__review/review.css">\n<script defer src="/__review/review.js"></script>\n'


class RequestError(Exception):
    def __init__(self, status, message):
        self.status = status
        self.message = message


def decoded_path(path):
    """Decode a URL path without allowing traversal or ambiguous separators."""
    if not path.startswith("/") or path.startswith("//"):
        raise RequestError(400, "Invalid path")
    try:
        path = unquote(path, errors="strict")
    except UnicodeDecodeError:
        raise RequestError(400, "Invalid path encoding") from None
    if (
        "\\" in path
        or path.startswith("//")
        or any(ord(char) < 32 or ord(char) == 127 for char in path)
        or any(part in (".", "..") for part in path.split("/"))
    ):
        raise RequestError(400, "Invalid path")
    return path


def inside(base, relative):
    candidate = (base / relative.lstrip("/")).resolve()
    if not candidate.is_relative_to(base.resolve()):
        raise RequestError(403, "Path is outside the served directory")
    return candidate


def source_for(page):
    path = decoded_path(page)
    relative = path.lstrip("/")
    if not relative or path.endswith("/"):
        candidates = [relative + "index.md", relative.rstrip("/") + ".md"]
    elif relative.endswith(".html"):
        candidates = [relative[:-5] + ".md"]
    else:
        candidates = [relative + ".md", relative + "/index.md"]
    for candidate in candidates:
        source = inside(DOCS, candidate)
        if source.is_file():
            return source.relative_to(ROOT).as_posix()
    return None


def valid_anchor(anchor):
    return (
        isinstance(anchor, dict)
        and set(anchor) == {"prefix", "suffix"}
        and all(isinstance(value, str) for value in anchor.values())
    )


def load_notes():
    try:
        with NOTES.open(encoding="utf-8") as stream:
            notes = json.load(stream)
    except FileNotFoundError:
        return []
    except (OSError, UnicodeError, ValueError, RecursionError) as error:
        raise RequestError(500, f"Cannot read notes: {error}") from error
    fields = ("page", "quote", "section", "comment", "id", "created")
    if not isinstance(notes, list) or any(
        not isinstance(note, dict)
        or any(not isinstance(note.get(field), str) for field in fields)
        or (note.get("source") is not None and not isinstance(note.get("source"), str))
        or "source" not in note
        or ("anchor" in note and not valid_anchor(note["anchor"]))
        for note in notes
    ):
        raise RequestError(500, "Notes file has an invalid format; it was not changed")
    try:
        json.dumps(notes, ensure_ascii=False).encode("utf-8")
    except (UnicodeEncodeError, RecursionError):
        raise RequestError(500, "Notes file has an invalid format; it was not changed") from None
    return notes


def save_notes(notes):
    name = None
    try:
        NOTES.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=NOTES.parent,
            prefix=".notes.",
            suffix=".tmp",
            delete=False,
        ) as stream:
            name = stream.name
            json.dump(notes, stream, ensure_ascii=False, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(name, NOTES)
    except OSError as error:
        raise RequestError(500, f"Cannot save notes: {error}") from error
    finally:
        if name is not None and os.path.exists(name):
            os.unlink(name)


class ReviewHandler(BaseHTTPRequestHandler):
    def check_request(self, mutation=False):
        hosts = self.headers.get_all("Host", [])
        port = self.server.server_port
        allowed = {f"127.0.0.1:{port}", f"localhost:{port}"}
        if len(hosts) != 1 or hosts[0].lower() not in allowed:
            raise RequestError(403, "Invalid Host header")
        origins = self.headers.get_all("Origin", [])
        if len(origins) > 1 or (origins and origins[0] != f"http://{hosts[0]}"):
            raise RequestError(403, "Invalid Origin header")
        if mutation and not origins:
            raise RequestError(403, "Origin header required")

    def respond(self, status, body, content_type, headers=()):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        for key, value in headers:
            self.send_header(key, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def json_response(self, status, value):
        self.respond(status, json.dumps(value, ensure_ascii=False).encode("utf-8"), "application/json; charset=utf-8")

    def handle_request(self):
        try:
            self.check_request(self.command in ("POST", "PATCH", "DELETE"))
            try:
                parts = urlsplit(self.path)
            except ValueError:
                raise RequestError(400, "Invalid request target") from None
            if parts.scheme or parts.netloc:
                raise RequestError(400, "Invalid request target")
            path = decoded_path(parts.path)
            if path == "/__review/api/notes":
                if self.command in ("GET", "HEAD"):
                    self.json_response(200, load_notes())
                elif self.command == "POST":
                    with NOTES_LOCK:
                        self.create_note()
                else:
                    raise RequestError(405, "Method not allowed")
            elif path.startswith("/__review/api/notes/"):
                note_id = path.removeprefix("/__review/api/notes/")
                with NOTES_LOCK:
                    if self.command == "PATCH":
                        self.edit_note(note_id)
                    elif self.command == "DELETE":
                        self.delete_note(note_id)
                    else:
                        raise RequestError(405, "Method not allowed")
            elif self.command in ("GET", "HEAD"):
                self.serve_file(path, parts.query)
            else:
                raise RequestError(404, "Not found")
        except RequestError as error:
            self.json_response(error.status, {"error": error.message})
        except OSError as error:
            self.json_response(500, {"error": f"File error: {error}"})

    do_GET = handle_request
    do_HEAD = handle_request
    do_POST = handle_request
    do_PATCH = handle_request
    do_DELETE = handle_request

    def read_json(self):
        if self.headers.get_content_type() != "application/json":
            raise RequestError(415, "Content-Type must be application/json")
        lengths = self.headers.get_all("Content-Length", [])
        if len(lengths) != 1 or not re.fullmatch(r"[0-9]+", lengths[0]):
            raise RequestError(400, "A valid Content-Length is required")
        if len(lengths[0]) > 10:
            raise RequestError(413, "Request body is too large")
        length = int(lengths[0])
        if length > MAX_BODY:
            raise RequestError(413, "Request body is too large")
        try:
            data = json.loads(self.rfile.read(length).decode("utf-8"))
        except (UnicodeError, ValueError, RecursionError):
            raise RequestError(400, "Invalid JSON body") from None
        return data

    def create_note(self):
        data = self.read_json()
        fields = ("page", "quote", "section", "comment")
        if (
            not isinstance(data, dict)
            or not set(fields) <= set(data) <= set(fields) | {"anchor"}
            or any(not isinstance(data[field], str) for field in fields)
            or not data["comment"].strip()
            or ("anchor" in data and not valid_anchor(data["anchor"]))
        ):
            raise RequestError(400, "Expected page, quote, section and non-empty comment strings and optional anchor")
        try:
            for field in fields:
                data[field].encode("utf-8")
            if "anchor" in data:
                for value in data["anchor"].values():
                    value.encode("utf-8")
        except UnicodeEncodeError:
            raise RequestError(400, "Fields must be valid UTF-8") from None
        page = data["page"]
        if "?" in page or "#" in page:
            raise RequestError(400, "Page must be an absolute path without query or fragment")
        source = source_for(page)
        notes = load_notes()
        note = {field: data[field] for field in fields}
        if "anchor" in data:
            note["anchor"] = data["anchor"]
        note.update(id=uuid4().hex, created=datetime.now(timezone.utc).isoformat(), source=source)
        notes.append(note)
        save_notes(notes)
        self.json_response(201, note)

    def edit_note(self, note_id):
        if not re.fullmatch(r"[0-9a-f]{32}", note_id):
            raise RequestError(400, "Invalid note id")
        data = self.read_json()
        if (
            not isinstance(data, dict)
            or set(data) != {"comment"}
            or not isinstance(data["comment"], str)
            or not data["comment"].strip()
        ):
            raise RequestError(400, "Expected a non-empty comment string")
        try:
            data["comment"].encode("utf-8")
        except UnicodeEncodeError:
            raise RequestError(400, "Fields must be valid UTF-8") from None
        notes = load_notes()
        for note in notes:
            if note["id"] == note_id:
                note["comment"] = data["comment"]
                save_notes(notes)
                self.json_response(200, note)
                return
        raise RequestError(404, "Note not found")

    def delete_note(self, note_id):
        if not re.fullmatch(r"[0-9a-f]{32}", note_id):
            raise RequestError(400, "Invalid note id")
        notes = load_notes()
        remaining = [note for note in notes if note["id"] != note_id]
        if len(remaining) == len(notes):
            raise RequestError(404, "Note not found")
        save_notes(remaining)
        self.json_response(200, {"deleted": note_id})

    def serve_file(self, path, query):
        if path in ("/__review/review.js", "/__review/review.css"):
            file = inside(ASSETS, path.rsplit("/", 1)[-1])
        elif path == "/__review" or path.startswith("/__review/"):
            raise RequestError(404, "Not found")
        else:
            file = inside(SITE, path)
            if file.is_dir():
                if not path.endswith("/"):
                    location = quote(path, safe="/") + "/"
                    if query:
                        location += "?" + query
                    self.respond(301, b"", "text/plain; charset=utf-8", [("Location", location)])
                    return
                file = inside(SITE, path + "index.html")
        if not file.is_file():
            raise RequestError(404, "Not found")
        body = file.read_bytes()
        content_type = mimetypes.guess_type(file.name)[0] or "application/octet-stream"
        if file.suffix.lower() in (".html", ".htm"):
            match = re.search(rb"</head\s*>", body, re.IGNORECASE)
            if match:
                body = body[: match.start()] + INJECTION + body[match.start() :]
            else:
                body = INJECTION + body
            content_type = "text/html; charset=utf-8"
        elif content_type.startswith("text/") or content_type in ("application/javascript", "application/json"):
            content_type += "; charset=utf-8"
        self.respond(200, body, content_type)


WATCH_PATHS = [
    DOCS,
    ROOT / "zensical.toml",
    ROOT / "herdr" / "README.md",
    ROOT / "lazyvim" / "customizations.md",
]


def build_command(clean=False):
    args = ["build", "--clean"] if clean else ["build"]
    if shutil.which("zensical"):
        return ["zensical", *args]
    if shutil.which("uvx"):
        return ["uvx", "zensical", *args]
    return None


def rebuild_site(clean=False):
    cmd = build_command(clean=clean)
    if cmd is None:
        print("Watch: neither 'zensical' nor 'uvx' found on PATH; skipping rebuild.", flush=True)
        return False
    print("Rebuilding documentation...", flush=True)
    result = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    if result.returncode == 0:
        print("Documentation rebuilt.", flush=True)
        return True
    print(f"Rebuild failed (exit {result.returncode}):\n{result.stderr or result.stdout}", flush=True)
    return False


def snapshot_mtimes():
    state = {}
    for target in WATCH_PATHS:
        if target.is_file():
            try:
                state[target] = target.stat().st_mtime_ns
            except OSError:
                pass
        elif target.is_dir():
            for path in target.rglob("*"):
                if path.is_file():
                    try:
                        state[path] = path.stat().st_mtime_ns
                    except OSError:
                        pass
    return state


def watch_loop(stop_event):
    previous = snapshot_mtimes()
    while not stop_event.wait(1.0):
        current = snapshot_mtimes()
        if current != previous:
            previous = current
            rebuild_site(clean=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--no-watch", action="store_true", help="Serve without watching for source changes")
    args = parser.parse_args()

    if not args.no_watch or not SITE.is_dir():
        if not rebuild_site(clean=True) and not SITE.is_dir():
            raise SystemExit(f"Built documentation not found at {SITE}; build the site first.")

    stop_event = threading.Event()
    if not args.no_watch:
        watcher = threading.Thread(target=watch_loop, args=(stop_event,), daemon=True)
        watcher.start()

    try:
        server = HTTPServer((HOST, PORT), ReviewHandler)
    except OSError as error:
        stop_event.set()
        raise SystemExit(f"Cannot start review server on {HOST}:{PORT}: {error}") from error
    mode = " (watching for changes)" if not args.no_watch else ""
    print(f"Review documentation at http://{HOST}:{PORT}/{mode}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        stop_event.set()
        server.server_close()


if __name__ == "__main__":
    main()
