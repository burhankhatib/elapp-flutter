#!/usr/bin/env python3
"""
Automated Google Play Console AAB Uploader for EL App (`ai.elapp.app`).

Uses the official Google Play Android Developer API v3 (`androidpublisher`) to:
1. Authenticate via `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`.
2. Upload the signed release `.aab` (`AAB_FILE_PATH`).
3. Assign it to `GOOGLE_PLAY_TRACK` (default: `internal`; supports `internal`,
   `alpha`, `beta`, `production`) with bilingual `en-US` and `ar` release notes.
4. Gracefully fall back from `status="completed"` to `status="draft"` if the
   Play Console app is still in initial Draft setup state.
5. Gracefully exit 0 if the current `versionCode` was already uploaded on a
   previous commit without a version bump.
"""

from __future__ import annotations

import json
import os
import socket
import sys
from pathlib import Path

import google_auth_httplib2
import httplib2
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError
from googleapiclient.http import MediaFileUpload

SCOPES = ["https://www.googleapis.com/auth/androidpublisher"]
MAX_RELEASE_NOTES_LEN = 495
HTTP_TIMEOUT_SECONDS = 600
UPLOAD_CHUNK_BYTES = 8 * 1024 * 1024


def _truncate_notes(text: str) -> str:
    cleaned = " ".join((text or "").strip().split())
    if len(cleaned) <= MAX_RELEASE_NOTES_LEN:
        return cleaned
    return cleaned[: MAX_RELEASE_NOTES_LEN - 1].rstrip() + "…"


def _extract_error_text(err: HttpError) -> str:
    try:
        raw = err.content.decode("utf-8", errors="replace")
    except Exception:
        raw = str(err)
    return f"{err} | {raw}"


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

    socket.setdefaulttimeout(HTTP_TIMEOUT_SECONDS)
    credentials = service_account.Credentials.from_service_account_info(
        sa_info, scopes=SCOPES
    )
    authed_http = google_auth_httplib2.AuthorizedHttp(
        credentials, http=httplib2.Http(timeout=HTTP_TIMEOUT_SECONDS)
    )
    service = build(
        "androidpublisher", "v3", http=authed_http, cache_discovery=False
    )

    print(
        f"🚀 Starting Google Play Console upload for '{package_name}' -> track '{track}' ({aab_path})..."
    )

    try:
        edit = service.edits().insert(body={}, packageName=package_name).execute(
            num_retries=3
        )
        edit_id = edit["id"]
    except HttpError as err:
        details = _extract_error_text(err)
        if "applicationNotFound" in details or "Package not found" in details:
            print(
                "::error::Google Play Console returned 'Package not found' for "
                f"'{package_name}'. Google Play requires uploading the VERY FIRST "
                ".aab manually once in the Play Console web UI to initialize the app; "
                "all subsequent releases will upload automatically.",
                file=sys.stderr,
            )
        else:
            print(f"::error::Failed to create Play Store edit: {details}", file=sys.stderr)
        return 1

    try:
        media = MediaFileUpload(
            str(aab_path),
            mimetype="application/octet-stream",
            chunksize=UPLOAD_CHUNK_BYTES,
            resumable=True,
        )
        upload_req = (
            service.edits()
            .bundles()
            .upload(packageName=package_name, editId=edit_id, media_body=media)
        )
        bundle_resp = None
        while bundle_resp is None:
            status, bundle_resp = upload_req.next_chunk(num_retries=3)
            if status:
                print(f"   Upload progress: {int(status.progress() * 100)}%")
        version_code = bundle_resp["versionCode"]
        print(f"✅ Uploaded AAB bundle with versionCode={version_code}")
    except HttpError as err:
        details = _extract_error_text(err)
        lower = details.lower()
        if (
            "already been used" in lower
            or "apkupgradeversionconflict" in lower
            or "version code" in lower and "already" in lower
        ):
            print(
                f"ℹ️ This versionCode is already present in Google Play Console ({details}). "
                "Skipping duplicate upload — bump 'version:' in pubspec.yaml for the next store release."
            )
            return 0
        print(f"::error::Failed to upload AAB bundle: {details}", file=sys.stderr)
        return 1

    bilingual_notes = [
        {"language": "en-US", "text": notes_en},
        {"language": "ar", "text": notes_ar},
    ]
    english_only_notes = [
        {"language": "en-US", "text": notes_en},
    ]

    def _assign_and_commit(
        release_status: str, notes_list: list[dict[str, str]]
    ) -> None:
        release_payload: dict[str, object] = {
            "name": release_name,
            "versionCodes": [str(version_code)],
            "status": release_status,
        }
        if notes_list:
            release_payload["releaseNotes"] = notes_list

        service.edits().tracks().update(
            packageName=package_name,
            editId=edit_id,
            track=track,
            body={"track": track, "releases": [release_payload]},
        ).execute()

        service.edits().commit(
            packageName=package_name,
            editId=edit_id,
        ).execute()

    attempts: list[tuple[str, list[dict[str, str]], str]] = [
        ("completed", bilingual_notes, "completed (en-US + ar)"),
        ("completed", english_only_notes, "completed (en-US)"),
        ("draft", bilingual_notes, "draft (en-US + ar)"),
        ("draft", english_only_notes, "draft (en-US)"),
        ("draft", [], "draft (no release notes)"),
    ]

    last_error_details = ""
    for idx, (status_candidate, notes_candidate, label) in enumerate(attempts):
        try:
            _assign_and_commit(status_candidate, notes_candidate)
            print(
                f"🎉 Successfully published versionCode={version_code} ({release_name}) "
                f"to Google Play Console track '{track}' [{label}]!"
            )
            return 0
        except HttpError as err:
            last_error_details = _extract_error_text(err)
            lower = last_error_details.lower()
            can_retry = (
                "draft" in lower
                or "language" in lower
                or "releasenotes" in lower
                or "localization" in lower
            )
            if can_retry and idx < len(attempts) - 1:
                print(
                    f"ℹ️ Attempt '{label}' rejected by Play Console ({last_error_details}); "
                    f"trying fallback '{attempts[idx + 1][2]}'..."
                )
                continue
            break

    print(
        f"::error::Failed to commit Google Play track '{track}': {last_error_details}",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    sys.exit(main())
