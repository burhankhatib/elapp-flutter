#!/usr/bin/env python3
"""
Automated Google Play Console AAB Uploader for EL App (`ai.elapp.app`).

Uses `google.auth.transport.requests.AuthorizedSession` (requests/urllib3,
avoiding legacy `httplib2` 60s timeout and HTTP 308 bugs) against the official
Google Play Android Developer REST API v3 (`androidpublisher`) to:
1. Authenticate via `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`.
2. Stream the signed release `.aab` (`AAB_FILE_PATH`) with a 600s read timeout.
3. Assign it to `GOOGLE_PLAY_TRACK` (default: `beta` = Open testing) with
   bilingual `en-US` and `ar` release notes.
4. Automatically handle Draft-app fallbacks, missing locale fallbacks,
   `changesNotSentForReview=true` commits, and duplicate `versionCode` guards.
"""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from urllib.parse import quote

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

SCOPES = ["https://www.googleapis.com/auth/androidpublisher"]
API_BASE = "https://androidpublisher.googleapis.com/androidpublisher/v3"
UPLOAD_BASE = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3"
MAX_RELEASE_NOTES_LEN = 495
CONNECT_TIMEOUT = 30
READ_TIMEOUT = 600


def _write_summary(markdown_line: str) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY", "").strip()
    if not summary_path:
        return
    try:
        with open(summary_path, "a", encoding="utf-8") as handle:
            handle.write(f"{markdown_line}\n")
    except OSError:
        pass


def _truncate_notes(text: str) -> str:
    cleaned = " ".join((text or "").strip().split())
    if len(cleaned) <= MAX_RELEASE_NOTES_LEN:
        return cleaned
    return cleaned[: MAX_RELEASE_NOTES_LEN - 1].rstrip() + "…"


def main() -> int:
    raw_sa = os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON", "").strip()
    if not raw_sa:
        print(
            "::notice::GOOGLE_PLAY_SERVICE_ACCOUNT_JSON is not set; skipping Google Play Console upload."
        )
        return 0

    aab_path = Path(
        os.environ.get(
            "AAB_FILE_PATH", "build/app/outputs/bundle/release/app-release.aab"
        )
    )
    if not aab_path.is_file():
        print(f"::error::Signed AAB file not found at {aab_path}", file=sys.stderr)
        return 1

    package_name = (
        os.environ.get("GOOGLE_PLAY_PACKAGE_NAME", "ai.elapp.app").strip()
        or "ai.elapp.app"
    )
    raw_track = (
        os.environ.get("GOOGLE_PLAY_TRACK", "beta").strip().lower()
        or "beta"
    )
    track_aliases = {
        "open": "beta",
        "open_testing": "beta",
        "open-testing": "beta",
        "closed": "alpha",
        "closed_testing": "alpha",
        "closed-testing": "alpha",
        "internal_testing": "internal",
        "internal-testing": "internal",
    }
    track = track_aliases.get(raw_track, raw_track)
    release_name = os.environ.get("RELEASE_NAME", "").strip() or aab_path.stem
    notes_en = _truncate_notes(
        os.environ.get(
            "RELEASE_NOTES_EN",
            "EL App update with performance, audio, and theological research improvements.",
        )
    )
    notes_ar = _truncate_notes(
        os.environ.get(
            "RELEASE_NOTES_AR",
            "تحديث جديد لتطبيق EL App يتضمن تحسينات في الأداء والصوتيات وأدوات البحث اللاهوتي.",
        )
    )

    try:
        sa_info = json.loads(raw_sa)
    except json.JSONDecodeError as exc:
        print(
            f"::error::GOOGLE_PLAY_SERVICE_ACCOUNT_JSON is not valid JSON: {exc}",
            file=sys.stderr,
        )
        return 1

    credentials = service_account.Credentials.from_service_account_info(
        sa_info, scopes=SCOPES
    )
    session = AuthorizedSession(credentials)
    pkg_enc = quote(package_name, safe="")

    size_mb = aab_path.stat().st_size / (1024 * 1024)
    print(
        f"🚀 Starting Google Play Console upload for '{package_name}' -> track '{track}' "
        f"({aab_path}, {size_mb:.1f} MB)..."
    )

    # 1. Create Edit
    edit_resp = session.post(
        f"{API_BASE}/applications/{pkg_enc}/edits",
        json={},
        timeout=(CONNECT_TIMEOUT, 60),
    )
    if edit_resp.status_code >= 400:
        details = f"HTTP {edit_resp.status_code}: {edit_resp.text}"
        if "applicationNotFound" in details or "Package not found" in details:
            print(
                "::error::Google Play Console returned 'Package not found' for "
                f"'{package_name}'. Upload the very first .aab manually once in "
                "Play Console; all future releases will upload automatically.",
                file=sys.stderr,
            )
        else:
            print(f"::error::Failed to create Play Store edit: {details}", file=sys.stderr)
        return 1

    edit_id = edit_resp.json()["id"]
    edit_enc = quote(str(edit_id), safe="")

    # 2. Stream Signed AAB Bundle
    with aab_path.open("rb") as aab_stream:
        upload_resp = session.post(
            f"{UPLOAD_BASE}/applications/{pkg_enc}/edits/{edit_enc}/bundles?uploadType=media",
            data=aab_stream,
            headers={"Content-Type": "application/octet-stream"},
            timeout=(CONNECT_TIMEOUT, READ_TIMEOUT),
        )

    if upload_resp.status_code >= 400:
        details = f"HTTP {upload_resp.status_code}: {upload_resp.text}"
        lower = details.lower()
        if (
            "already been used" in lower
            or "apkupgradeversionconflict" in lower
            or ("version code" in lower and "already" in lower)
        ):
            session.delete(
                f"{API_BASE}/applications/{pkg_enc}/edits/{edit_enc}",
                timeout=(CONNECT_TIMEOUT, 30),
            )
            print(
                f"ℹ️ This versionCode ({release_name}) is already present in Google Play Console. "
                "Skipping duplicate upload — bump 'version:' in pubspec.yaml for the next store release."
            )
            _write_summary(
                f"- **Google Play Console (`{package_name}`)**: Skipped duplicate `versionCode` for `{release_name}` (already published on Play Console). Bump `version:` in `pubspec.yaml` to publish a new bundle."
            )
            return 0
        print(f"::error::Failed to upload AAB bundle: {details}", file=sys.stderr)
        return 1

    bundle_json = upload_resp.json()
    version_code = bundle_json["versionCode"]
    print(f"✅ Uploaded AAB bundle with versionCode={version_code}")

    bilingual_notes = [
        {"language": "en-US", "text": notes_en},
        {"language": "ar", "text": notes_ar},
    ]
    english_only_notes = [
        {"language": "en-US", "text": notes_en},
    ]

    attempts: list[tuple[str, list[dict[str, str]], str]] = [
        ("completed", bilingual_notes, "completed (en-US + ar)"),
        ("completed", english_only_notes, "completed (en-US)"),
        ("draft", bilingual_notes, "draft (en-US + ar)"),
        ("draft", english_only_notes, "draft (en-US)"),
        ("draft", [], "draft (no release notes)"),
    ]

    track_enc = quote(track, safe="")
    last_error = ""

    for idx, (status_candidate, notes_candidate, label) in enumerate(attempts):
        release_payload: dict[str, object] = {
            "name": release_name,
            "versionCodes": [str(version_code)],
            "status": status_candidate,
        }
        if notes_candidate:
            release_payload["releaseNotes"] = notes_candidate

        track_resp = session.put(
            f"{API_BASE}/applications/{pkg_enc}/edits/{edit_enc}/tracks/{track_enc}",
            json={"track": track, "releases": [release_payload]},
            timeout=(CONNECT_TIMEOUT, 120),
        )
        if track_resp.status_code >= 400:
            last_error = f"Track update HTTP {track_resp.status_code}: {track_resp.text}"
            lower = last_error.lower()
            if (
                "draft" in lower
                or "language" in lower
                or "releasenotes" in lower
                or "localization" in lower
            ) and idx < len(attempts) - 1:
                print(
                    f"ℹ️ Track update '{label}' rejected ({last_error}); "
                    f"trying '{attempts[idx + 1][2]}'..."
                )
                continue
            break

        # Commit edit (first standard commit, then changesNotSentForReview=true if needed)
        commit_resp = session.post(
            f"{API_BASE}/applications/{pkg_enc}/edits/{edit_enc}:commit",
            timeout=(CONNECT_TIMEOUT, 120),
        )
        if commit_resp.status_code >= 400 and (
            "changesnotsentforreview" in commit_resp.text.lower()
            or "cannot be sent for review automatically" in commit_resp.text.lower()
        ):
            print(
                "ℹ️ Play Console requires changesNotSentForReview=true; retrying commit..."
            )
            commit_resp = session.post(
                f"{API_BASE}/applications/{pkg_enc}/edits/{edit_enc}:commit?changesNotSentForReview=true",
                timeout=(CONNECT_TIMEOUT, 120),
            )

        if commit_resp.status_code < 400:
            print(
                f"🎉 Successfully published versionCode={version_code} ({release_name}) "
                f"to Google Play Console track '{track}' [{label}]!"
            )
            _write_summary(
                f"- **Google Play Console (`{package_name}`)**: Published `versionCode={version_code}` (`{release_name}`) to track `{track}` (`{label}`)."
            )
            return 0

        last_error = f"Commit HTTP {commit_resp.status_code}: {commit_resp.text}"
        lower = last_error.lower()
        if (
            "draft" in lower
            or "language" in lower
            or "releasenotes" in lower
            or "localization" in lower
        ) and idx < len(attempts) - 1:
            print(
                f"ℹ️ Commit '{label}' rejected ({last_error}); "
                f"trying '{attempts[idx + 1][2]}'..."
            )
            continue
        break

    print(
        f"::error::Failed to commit Google Play track '{track}': {last_error}",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    sys.exit(main())
