import json
import os
from pathlib import Path

from google_auth_oauthlib.flow import InstalledAppFlow

root = Path.home() / ".config/fbj-google-mcp"
target = root / "gcloud/application_default_credentials.json"
creds = InstalledAppFlow.from_client_secrets_file(
    str(root / "oauth-client.json"),
    scopes=["https://www.googleapis.com/auth/adwords"],
).run_local_server(port=0, open_browser=False, access_type="offline", prompt="consent")
data = {
    "type": "authorized_user",
    "client_id": creds.client_id,
    "client_secret": creds.client_secret,
    "refresh_token": creds.refresh_token,
    "quota_project_id": "find-best-job-marketing",
}
target.parent.mkdir(parents=True, exist_ok=True)
with os.fdopen(os.open(target, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as out:
    json.dump(data, out)
print("saved", target)
print("scopes", creds.granted_scopes)
