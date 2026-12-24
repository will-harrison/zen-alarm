"""Puts a build's notes from BUILD_NOTES.md into TestFlight's "What to Test".

Usage: testflight_notes.py BUILD_NUMBER
Needs ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_P8 or ASC_KEY_P8_BASE64.
"""

import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1/"
BUNDLE_ID = "com.willharrison.zenalarm"
LOCALE = "en-US"
NOTES_FILE = os.path.join(os.path.dirname(__file__), "../../BUILD_NOTES.md")
BUILD_IN_HEADING = re.compile(r"\((\d+)\)")
WAIT_MINUTES = 45


def sections(log):
    """(heading, text) for each "## " section, top first."""
    parts = re.split(r"^## (.+)$", log, flags=re.M)[1:]
    return [(h.strip(), t.strip()) for h, t in zip(parts[::2], parts[1::2])]


def notes_for(log, build):
    """The section headed with this build number, or the top one for a new build, plus "What to try"."""
    found = sections(log)
    if not found:
        raise ValueError("BUILD_NOTES.md has no sections")
    heading, text = next((s for s in found if f"({build})" in s[0]), found[0])
    if not text:
        raise ValueError(f"The section '{heading}' is empty")
    text = "\n\n".join([text, *(t for h, t in found if h == "What to try")])
    # Apple allows 4000 bytes and no emoji or "<". TestFlight shows Markdown as typed.
    if len(text.encode()) > 4000:
        raise ValueError(f"The section '{heading}' is over 4000 bytes")
    if bad := re.search("[<*`\\[\u2600-\u27bf\U0001f000-\U0001ffff]", text):
        raise ValueError(f"The section '{heading}' has {bad[0]!r}. Use plain text and '- ' lists")
    return text


def token():
    def part(raw):
        return base64.urlsafe_b64encode(raw).rstrip(b"=")

    now = int(time.time())
    # PQ-TODO: Apple accepts only ES256 here. Move to ML-DSA when App Store Connect does.
    header = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}
    claims = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
    unsigned = part(json.dumps(header).encode()) + b"." + part(json.dumps(claims).encode())
    key = os.environ.get("ASC_KEY_P8", "").encode() or base64.b64decode(os.environ["ASC_KEY_P8_BASE64"])
    with tempfile.NamedTemporaryFile() as f:  # readable only by this user, deleted right after
        f.write(key)
        f.flush()
        der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", f.name],
                             input=unsigned, check=True, capture_output=True).stdout
    # openssl wraps the two numbers in DER (30 len 02 len r 02 len s). Apple wants 32 bytes of each.
    r_end = 4 + der[3]
    numbers = der[4:r_end], der[r_end + 2:]
    signature = b"".join(int.from_bytes(n, "big").to_bytes(32, "big") for n in numbers)
    return (unsigned + b"." + part(signature)).decode()


def call(method, path, body=None):
    request = urllib.request.Request(
        API + path, method=method, data=json.dumps(body).encode() if body else None,
        headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        details = [e.get("detail") for e in json.loads(error.read() or b"{}").get("errors", [])]
        sys.exit(f"Apple answered {error.code} to {method} {path.split('?')[0]}: {details}")


def find(kind, **filters):
    query = urllib.parse.urlencode({f"filter[{k}]": v for k, v in filters.items()})
    return call("GET", f"{kind}?{query}")["data"]


def send(build, text):
    app = next(a["id"] for a in find("apps", bundleId=BUNDLE_ID) if a["attributes"]["bundleId"] == BUNDLE_ID)
    # Notes can be saved as soon as the build shows up, before Apple finishes processing it.
    for _ in range(WAIT_MINUTES):
        if builds := find("builds", app=app, version=build):
            break
        time.sleep(60)
    else:
        sys.exit(f"Build {build} didn't show up in App Store Connect within {WAIT_MINUTES} minutes")
    build_id = builds[0]["id"]

    existing = call("GET", f"builds/{build_id}/betaBuildLocalizations")["data"]
    data = {"type": "betaBuildLocalizations", "attributes": {"whatsNew": text}}
    if ours := next((e for e in existing if e["attributes"]["locale"] == LOCALE), None):
        path = f"betaBuildLocalizations/{ours['id']}"
        saved = call("PATCH", path, {"data": {**data, "id": ours["id"]}})
    else:
        data["attributes"]["locale"] = LOCALE
        data["relationships"] = {"build": {"data": {"type": "builds", "id": build_id}}}
        saved = call("POST", "betaBuildLocalizations", {"data": data})
    if saved["data"]["attributes"]["whatsNew"] != text:
        sys.exit("Apple saved different text than was sent")


if __name__ == "__main__":
    build_number = sys.argv[1]
    with open(NOTES_FILE, encoding="utf-8") as notes_file:
        notes = notes_for(notes_file.read(), build_number)
    send(build_number, notes)
    print(f"What to Test for build {build_number}:\n\n{notes}")
