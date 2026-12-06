"""Upload local PDFs to a Google Drive folder, checking content before creation."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import sys
from tempfile import NamedTemporaryFile


def desktop_credentials(client_config, scopes):
    from google.auth.exceptions import RefreshError
    from google.auth.transport.requests import Request
    from google.oauth2.credentials import Credentials
    from google_auth_oauthlib.flow import InstalledAppFlow

    client_id = client_config["installed"]["client_id"]
    cache_dir = Path(os.environ.get("APPDATA") or Path.home() / ".config") / "autobiblio"
    client_key = hashlib.sha256(client_id.encode()).hexdigest()
    token_file = cache_dir / f"drive-{client_key}.json"
    if token_file.is_file():
        credentials = Credentials.from_authorized_user_file(str(token_file), scopes)
        if credentials.valid:
            return credentials
        try:
            credentials.refresh(Request())
        except RefreshError as error:
            if not any(isinstance(detail, dict) and detail.get("error") == "invalid_grant"
                       for detail in error.args):
                raise
        else:
            return credentials

    flow = InstalledAppFlow.from_client_config(client_config, scopes)
    credentials = flow.run_local_server(port=0, prompt="consent")
    cache_dir.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(mode="w", encoding="utf-8", dir=cache_dir, delete=False) as token:
        token_path = Path(token.name)
        token.write(credentials.to_json())
    try:
        token_path.replace(token_file)
    finally:
        token_path.unlink(missing_ok=True)
    return credentials


def load_credentials(scopes):
    import google.auth

    credentials_path = os.environ.get("GOOGLE_APPLICATION_CREDENTIALS")
    if credentials_path:
        with Path(credentials_path).open(encoding="utf-8") as source:
            client_config = json.load(source)
        if "installed" in client_config:
            return desktop_credentials(client_config, scopes)
        if "refresh_token" in client_config:
            client_config.setdefault("type", "authorized_user")
        credentials, _ = google.auth.load_credentials_from_dict(client_config, scopes=scopes)
        return credentials
    credentials, _ = google.auth.default(scopes=scopes)
    return credentials


def existing_hashes(files, folder_id, folder):
    query = f"'{folder_id}' in parents and trashed = false"
    options = {"q": query, "fields": "nextPageToken,incompleteSearch,files(sha256Checksum)",
               "pageSize": 1000, "supportsAllDrives": True}
    if folder.get("driveId"):
        options.update(corpora="drive", driveId=folder["driveId"],
                       includeItemsFromAllDrives=True)

    hashes = set()
    while True:
        page = files.list(**options).execute(num_retries=3)
        if page.get("incompleteSearch"):
            raise RuntimeError("Drive returned an incomplete folder listing.")
        hashes.update(item["sha256Checksum"] for item in page.get("files", [])
                      if item.get("sha256Checksum"))
        token = page.get("nextPageToken")
        if not token:
            return hashes
        options["pageToken"] = token


def upload_pdfs(files, media_upload, folder_id, pdfs):
    folder = files.get(
        fileId=folder_id, fields="mimeType,trashed,driveId,capabilities(canAddChildren)",
        supportsAllDrives=True,
    ).execute(num_retries=3)
    if (folder.get("mimeType") != "application/vnd.google-apps.folder"
            or folder.get("trashed") or not folder.get("capabilities", {}).get("canAddChildren")):
        raise RuntimeError("GOOGLE_DRIVE_FOLDER_ID must identify a writable Drive folder.")

    hashes = existing_hashes(files, folder_id, folder)
    for path in pdfs:
        with path.open("rb") as source:
            checksum = hashlib.file_digest(source, "sha256").hexdigest()
            if checksum in hashes:
                print(f"Already in Drive: {path.name}")
                continue
            source.seek(0)
            uploaded = files.create(
                body={"name": path.name, "parents": [folder_id]},
                media_body=media_upload(source, mimetype="application/pdf", resumable=True),
                fields="id,sha256Checksum",
                supportsAllDrives=True,
            ).execute()
            if uploaded.get("sha256Checksum") != checksum:
                raise RuntimeError(f"Drive did not confirm the expected checksum for {path.name}.")
            hashes.add(checksum)
            print(f"Uploaded: {path.name} ({uploaded['id']})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input_dir", type=Path)
    args = parser.parse_args()
    folder_id = os.environ.get("GOOGLE_DRIVE_FOLDER_ID", "").strip()
    if not folder_id:
        print("Google Drive upload skipped: GOOGLE_DRIVE_FOLDER_ID is not set.")
        return 0
    if not all(char.isascii() and (char.isalnum() or char in "-_") for char in folder_id):
        parser.error("GOOGLE_DRIVE_FOLDER_ID must be a folder ID.")

    try:
        if not args.input_dir.exists():
            print("No PDFs to upload.")
            return 0
        pdfs = sorted(
            path for path in args.input_dir.iterdir()
            if path.is_file() and path.suffix.lower() == ".pdf"
        )
        if not pdfs:
            print("No PDFs to upload.")
            return 0

        from googleapiclient.discovery import build
        from googleapiclient.http import MediaIoBaseUpload

        scopes = ["https://www.googleapis.com/auth/drive"]
        credentials = load_credentials(scopes)
        with build("drive", "v3", credentials=credentials) as drive:
            upload_pdfs(drive.files(), MediaIoBaseUpload, folder_id, pdfs)
    except Exception as error:
        print(f"Google Drive upload failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
