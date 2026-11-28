import http.client
import importlib.util
import json
from pathlib import Path
import tempfile
import threading
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location("review_docs", Path(__file__).resolve().parent.parent / "review-docs.py")
review = importlib.util.module_from_spec(spec)
spec.loader.exec_module(review)


class ReviewServerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name).resolve()
        self.site = root / "site"
        self.docs = root / "docs"
        self.assets = root / ".agents" / "skills" / "artifact-review"
        self.notes = root / ".agents" / "skills" / "artifact-review" / "review-data" / "notes.json"
        for directory in (self.site, self.docs / "user", self.assets):
            directory.mkdir(parents=True)
        (self.site / "index.html").write_text("<html><head></head><body>Docs</body></html>")
        (self.docs / "user" / "install.md").write_text("# Install")
        self.settings = patch.multiple(review, ROOT=root, SITE=self.site, DOCS=self.docs,
                                       ASSETS=self.assets, NOTES=self.notes)
        self.settings.start()
        self.addCleanup(self.settings.stop)
        self.server = None
        self.addCleanup(self.stop_server)
        self.start_server()

    def start_server(self):
        self.server = review.HTTPServer(("127.0.0.1", 0), review.ReviewHandler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def stop_server(self):
        if self.server is not None:
            self.server.shutdown()
            self.thread.join()
            self.server.server_close()
            self.server = None

    def request(self, method, path, data=None, headers=None):
        port = self.server.server_port
        connection = http.client.HTTPConnection("127.0.0.1", port, timeout=3)
        self.addCleanup(connection.close)
        request_headers = {"Origin": f"http://127.0.0.1:{port}"}
        request_headers.update(headers or {})
        request_headers = {key: value for key, value in request_headers.items() if value is not None}
        body = None
        if data is not None:
            body = data if isinstance(data, bytes) else json.dumps(data).encode("utf-8")
            request_headers["Content-Type"] = "application/json"
        connection.request(method, path, body=body, headers=request_headers)
        response = connection.getresponse()
        return response.status, response.read()

    def test_notes_survive_restart_and_delete(self):
        note = {"page": "/user/install/", "quote": "Café", "section": "Install",
                "comment": "Clarify this", "anchor": {"prefix": "before", "suffix": "after"}}
        status, body = self.request("POST", "/__review/api/notes", note)
        self.assertEqual(status, 201)
        created = json.loads(body)
        self.assertEqual(created["source"], "docs/user/install.md")
        self.assertEqual(created["anchor"], note["anchor"])
        self.assertTrue(created["id"])
        self.assertTrue(created["created"])
        self.assertEqual(json.loads(self.notes.read_text(encoding="utf-8")), [created])

        self.stop_server()
        self.start_server()
        status, body = self.request("GET", "/__review/api/notes")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body), [created])
        status, body = self.request("PATCH", "/__review/api/notes/" + created["id"],
                                    {"comment": "Updated comment"})
        self.assertEqual(status, 200)
        updated = {**created, "comment": "Updated comment"}
        self.assertEqual(json.loads(body), updated)
        self.stop_server()
        self.start_server()
        status, body = self.request("GET", "/__review/api/notes")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body), [updated])
        status, _ = self.request("DELETE", "/__review/api/notes/" + created["id"])
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(self.notes.read_text(encoding="utf-8")), [])
        self.stop_server()
        self.start_server()
        status, body = self.request("GET", "/__review/api/notes")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body), [])

    def test_rejects_hostile_origin_and_host_without_changing_notes(self):
        note = {"page": "/", "quote": "", "section": "", "comment": "Hello"}
        status, body = self.request("POST", "/__review/api/notes", note)
        self.assertEqual(status, 201)
        created = json.loads(body)
        for method, path, headers in (
            ("GET", "/__review/api/notes", {"Host": "evil.example"}),
            ("GET", "/__review/api/notes", {"Origin": "https://evil.example"}),
            ("POST", "/__review/api/notes", {"Origin": "https://evil.example"}),
            ("PATCH", "/__review/api/notes/" + created["id"], {"Origin": "https://evil.example"}),
            ("PATCH", "/__review/api/notes/" + created["id"], {"Host": "evil.example"}),
            ("PATCH", "/__review/api/notes/" + created["id"], {"Origin": None}),
            ("DELETE", "/__review/api/notes/" + created["id"], {"Host": "evil.example"}),
        ):
            with self.subTest(method=method, headers=headers):
                payload = note if method == "POST" else {"comment": "Changed"} if method == "PATCH" else None
                status, _ = self.request(method, path, payload, headers)
                self.assertEqual(status, 403)
        self.assertEqual(json.loads(self.notes.read_text(encoding="utf-8")), [created])

    def test_invalid_mutations_leave_existing_notes_unchanged(self):
        note = {"page": "/", "quote": "", "section": "", "comment": "Original"}
        status, body = self.request("POST", "/__review/api/notes", note)
        self.assertEqual(status, 201)
        created = json.loads(body)
        path = "/__review/api/notes/" + created["id"]
        cases = (
            ("PATCH", path, {"comment": " "}, 400),
            ("PATCH", path, {"comment": "Changed", "page": "/other"}, 400),
            ("PATCH", path, {"comment": 7}, 400),
            ("PATCH", path, b"{broken", 400),
            ("PATCH", path, {"comment": "Changed"}, 413),
            ("PATCH", "/__review/api/notes/not-an-id", {"comment": "Changed"}, 400),
            ("PATCH", "/__review/api/notes/" + "0" * 32, {"comment": "Changed"}, 404),
            ("POST", "/__review/api/notes", {**note, "anchor": {"prefix": 1, "suffix": ""}}, 400),
            ("POST", "/__review/api/notes", {**note, "anchor": {"prefix": ""}}, 400),
            ("POST", "/__review/api/notes", {**note, "anchor": {"prefix": "\ud800", "suffix": ""}}, 400),
        )
        for method, target, payload, expected in cases:
            with self.subTest(method=method, target=target, expected=expected):
                headers = {"Content-Length": str(review.MAX_BODY + 1)} if expected == 413 else None
                status, _ = self.request(method, target, payload, headers)
                self.assertEqual(status, expected)
        status, body = self.request("GET", "/__review/api/notes")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body), [created])

    def test_edit_note_without_anchor(self):
        note = {"page": "/", "quote": "", "section": "", "comment": "Old"}
        status, body = self.request("POST", "/__review/api/notes", note)
        self.assertEqual(status, 201)
        created = json.loads(body)
        self.assertNotIn("anchor", created)
        status, body = self.request("PATCH", "/__review/api/notes/" + created["id"],
                                    {"comment": "New"})
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body), {**created, "comment": "New"})

    def test_corrupt_notes_are_not_overwritten(self):
        self.notes.parent.mkdir(parents=True)
        self.notes.write_text("{broken", encoding="utf-8")
        note = {"page": "/", "quote": "", "section": "", "comment": "Hello"}
        status, body = self.request("POST", "/__review/api/notes", note)
        self.assertEqual(status, 500)
        self.assertIn("error", json.loads(body))
        status, _ = self.request("PATCH", "/__review/api/notes/" + "0" * 32,
                                 {"comment": "Changed"})
        self.assertEqual(status, 500)
        self.assertEqual(self.notes.read_text(encoding="utf-8"), "{broken")

    def test_injection_only_changes_served_html(self):
        original = (self.site / "index.html").read_text()
        status, body = self.request("GET", "/")
        self.assertEqual(status, 200)
        self.assertIn(b'/__review/review.js', body)
        self.assertIn(b'/__review/review.css', body)
        self.assertEqual((self.site / "index.html").read_text(), original)


if __name__ == "__main__":
    unittest.main()
