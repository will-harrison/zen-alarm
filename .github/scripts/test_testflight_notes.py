"""Run: python3 .github/scripts/test_testflight_notes.py"""

import json
import os
import subprocess
import tempfile
import unittest
from unittest import mock

import testflight_notes as tn

LOG = """# Build notes

Intro, never sent.

## Next build

- New thing

## 1.0 (27), December 23, 2026

- Same app

## 0.1.0 (2), December 1, 2026

- Older
"""


class NotesFor(unittest.TestCase):
    def test_new_build_gets_the_top_section_without_its_heading(self):
        self.assertEqual(tn.notes_for(LOG, "28"), "- New thing")

    def test_a_build_with_its_own_section_gets_that_one(self):
        self.assertEqual(tn.notes_for(LOG, "27"), "- Same app")

    def test_build_numbers_match_whole(self):
        self.assertEqual(tn.notes_for(LOG, "2"), "- Older")
        self.assertEqual(tn.notes_for(LOG, "7"), "- New thing")

    def test_refuses_what_apple_refuses(self):
        for bad in ("", "a < b", "Hi \U0001F600", "**bold**", "`code`", "[a](b)", "é" * 2001):
            with self.subTest(bad[:10]), self.assertRaises(ValueError):
                tn.notes_for(f"## Next build\n\n{bad}\n", "1")
        self.assertEqual(len(tn.notes_for("## Next build\n" + "é" * 2000, "1")), 2000)

    def test_what_to_try_goes_with_every_build(self):
        log = LOG + "\n## What to try\n\nSet an alarm.\n"
        self.assertEqual(tn.notes_for(log, "28"), "- New thing\n\nSet an alarm.")
        self.assertEqual(tn.notes_for(log, "27"), "- Same app\n\nSet an alarm.")

    def test_the_next_files_introduction_is_left_out(self):
        self.assertEqual(tn.notes_for("# Notes\n\n## Next build\n- New\n\n# Guide\n\nIntro\n", "1"), "- New")

    def test_the_limit_counts_what_to_try(self):
        with self.assertRaises(ValueError):
            tn.notes_for(f"## Next build\n{'a' * 3000}\n## What to try\n{'a' * 1000}\n", "1")

    def test_no_sections(self):
        with self.assertRaises(ValueError):
            tn.notes_for("# Build notes\n", "1")

    def test_shell_text_stays_text(self):
        text = '$(touch /tmp/x); "quotes" \\ $HOME'
        self.assertEqual(tn.notes_for(f"## Next build\n{text}\n", "1"), text)

    def test_every_section_in_the_real_files_can_be_sent(self):
        log = tn.read_docs()
        self.assertIn("What to try", dict(tn.sections(log)))
        for heading, _ in tn.sections(log):
            build = tn.BUILD_IN_HEADING.search(heading)
            with self.subTest(heading):
                tn.notes_for(log, build[1] if build else "new")


class Token(unittest.TestCase):
    def test_signature_verifies_and_is_apples_shape(self):
        key = subprocess.run(["openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout"],
                             check=True, capture_output=True).stdout
        with tempfile.TemporaryDirectory() as d:
            private, public, der = (os.path.join(d, n) for n in ("k", "p", "s"))
            with open(private, "wb") as f:
                f.write(key)
            subprocess.run(["openssl", "ec", "-in", private, "-pubout", "-out", public],
                           check=True, capture_output=True)
            env = {"ASC_KEY_ID": "KID", "ASC_ISSUER_ID": "ISS", "ASC_KEY_P8": key.decode()}
            # Repeats cover r and s values with leading zeros or a sign byte.
            for _ in range(40):
                with mock.patch.dict(os.environ, env):
                    head, body, sig = tn.token().split(".")
                raw = tn.base64.urlsafe_b64decode(sig + "==")
                self.assertEqual(len(raw), 64)
                ints = b"".join(self.der_int(raw[i:i + 32]) for i in (0, 32))
                with open(der, "wb") as f:
                    f.write(b"\x30" + bytes([len(ints)]) + ints)
                subprocess.run(["openssl", "dgst", "-sha256", "-verify", public, "-signature", der],
                               input=f"{head}.{body}".encode(), check=True, capture_output=True)
            claims = json.loads(tn.base64.urlsafe_b64decode(body + "=="))
            self.assertEqual(claims["aud"], "appstoreconnect-v1")
            self.assertLessEqual(claims["exp"] - claims["iat"], 20 * 60)

    @staticmethod
    def der_int(b):
        b = b.lstrip(b"\0") or b"\0"
        b = b"\0" + b if b[0] & 0x80 else b
        return b"\x02" + bytes([len(b)]) + b


class Send(unittest.TestCase):
    APPS = {"data": [{"id": "9", "attributes": {"bundleId": tn.BUNDLE_ID + ".other"}},
                     {"id": "1", "attributes": {"bundleId": tn.BUNDLE_ID}}]}

    def run_send(self, answers):
        calls = []

        def fake(method, path, body=None):
            calls.append((method, path, body))
            return answers.pop(0)

        with mock.patch.object(tn, "call", fake), mock.patch.object(tn.time, "sleep"):
            tn.send("28", "- New")
        return calls

    def saved(self, text="- New"):
        return {"data": {"attributes": {"whatsNew": text}}}

    def test_waits_for_the_build_then_fills_the_empty_text_apple_made(self):
        calls = self.run_send([self.APPS, {"data": []}, {"data": [{"id": "B"}]},
                               {"data": [{"id": "L", "attributes": {"locale": "en-US"}}]}, self.saved()])
        self.assertIn("filter%5Bapp%5D=1&", calls[1][1])
        self.assertIn("filter%5Bversion%5D=28", calls[1][1])
        self.assertEqual(calls[-1][:2], ("PATCH", "betaBuildLocalizations/L"))
        self.assertEqual(calls[-1][2]["data"]["attributes"], {"whatsNew": "- New"})

    def test_adds_the_text_when_the_build_has_none_in_english(self):
        calls = self.run_send([self.APPS, {"data": [{"id": "B"}]},
                               {"data": [{"id": "F", "attributes": {"locale": "fr-FR"}}]}, self.saved()])
        self.assertEqual(calls[-1][:2], ("POST", "betaBuildLocalizations"))
        self.assertEqual(calls[-1][2]["data"]["attributes"], {"locale": "en-US", "whatsNew": "- New"})
        self.assertEqual(calls[-1][2]["data"]["relationships"]["build"]["data"]["id"], "B")

    def test_fails_when_the_build_never_shows_up(self):
        with mock.patch.object(tn, "WAIT_MINUTES", 2), self.assertRaises(SystemExit):
            self.run_send([self.APPS] + [{"data": []}] * 10)

    def test_fails_when_apple_saved_something_else(self):
        with self.assertRaises(SystemExit):
            self.run_send([self.APPS, {"data": [{"id": "B"}]}, {"data": []}, self.saved("")])


if __name__ == "__main__":
    unittest.main()
