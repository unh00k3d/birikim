"""Monthly TÜFE update, run by .github/workflows/tufe.yml.

    python tool/tufe/update_tufe.py fetch assets/data/tufe.json
        Fetches the TCMB EVDS series TP.GENENDEKS.T1 (key in EVDS_API_KEY)
        and rewrites the file when the series changed. Fails, and leaves the
        file alone, when the answer looks wrong.

    python tool/tufe/update_tufe.py firestore assets/data/tufe.json
        Writes the file's months to the Firestore document inflation/tufe
        with the service account JSON in FIREBASE_SERVICE_ACCOUNT. Needs
        `pip install google-auth requests`.

The app never calls EVDS: the key must not ship in the APK (docs/07).
Only the standard library is used for fetching and parsing, so the parser
tests run anywhere with `python -m unittest discover -s tool/tufe`.
"""

import json
import os
import re
import sys
import urllib.request

SERIES = "TP.GENENDEKS.T1"
SOURCE = "TCMB EVDS, TP.GENENDEKS.T1 (TÜFE 2003=100)"
FIRST_MONTH = "2020-01"

# EVDS3 takes the query as path parameters and the key as a header, so the
# key never appears in a URL or a log. Overridable in case EVDS moves again.
EVDS_URL = os.environ.get("EVDS_URL", "https://evds3.tcmb.gov.tr/igmevdsms-dis/")


class BadSeries(Exception):
    """The EVDS answer can't be trusted; the run fails and nothing is written."""


def evds_url(start="01-01-2020", end="31-12-2100"):
    return f"{EVDS_URL}series={SERIES}&startDate={start}&endDate={end}&type=json"


def fetch_evds(key, timeout=60):
    req = urllib.request.Request(
        evds_url(), headers={"key": key, "User-Agent": "birikim-tufe-update"}
    )
    with urllib.request.urlopen(req, timeout=timeout) as res:
        return json.loads(res.read().decode("utf-8"))


_YEAR_MONTH = re.compile(r"^(\d{4})-(\d{1,2})$")  # 2026-9, 2026-09
_MONTH_YEAR = re.compile(r"^(?:\d{1,2}-)?(\d{1,2})-(\d{4})$")  # 09-2026, 01-09-2026


def month_key(tarih):
    """EVDS 'Tarih' of a monthly series → 'YYYY-MM'."""
    tarih = str(tarih).strip()
    m = _YEAR_MONTH.match(tarih)
    if m:
        year, month = m.group(1), m.group(2)
    else:
        m = _MONTH_YEAR.match(tarih)
        if not m:
            raise BadSeries(f"unknown date format: {tarih!r}")
        month, year = m.group(1), m.group(2)
    if not 1 <= int(month) <= 12:
        raise BadSeries(f"bad month: {tarih!r}")
    return f"{year}-{int(month):02d}"


def parse_evds(payload):
    """EVDS JSON → {'YYYY-MM': index}, from FIRST_MONTH on.

    Months not published yet come back as null and are skipped.
    """
    items = payload.get("items") if isinstance(payload, dict) else None
    if not isinstance(items, list) or not items:
        raise BadSeries("no items in the EVDS answer")
    field = SERIES.replace(".", "_")
    months = {}
    for item in items:
        raw = item.get(field)
        if raw is None or (isinstance(raw, str) and raw.strip() in ("", "null")):
            continue
        try:
            value = float(raw)
        except (TypeError, ValueError):
            raise BadSeries(f"not a number: {raw!r}") from None
        if not value > 0:
            raise BadSeries(f"not a positive index: {raw!r}")
        key = month_key(item.get("Tarih"))
        if key >= FIRST_MONTH:
            months[key] = round(value, 2)
    if not months:
        raise BadSeries(f"no values for {SERIES}")
    return dict(sorted(months.items()))


def check_against(current, fetched):
    """Fails when [fetched] lacks a month [current] has (a cut-off answer)."""
    missing = sorted(set(current) - set(fetched))
    if missing:
        raise BadSeries(f"months missing from EVDS: {', '.join(missing[:5])}")


def dump(months):
    """Same layout as the bundled file, so a new month is a two-line diff."""
    return json.dumps({"source": SOURCE, "months": months}, indent=1, ensure_ascii=False)


def read_months(path):
    with open(path, encoding="utf-8") as f:
        return {k: float(v) for k, v in json.load(f)["months"].items()}


def firestore_body(project_id, months):
    """A Firestore REST `commit` that replaces inflation/tufe; `updatedAt` is
    the server time, as in docs/06-data-model.md."""
    name = f"projects/{project_id}/databases/(default)/documents/inflation/tufe"
    return {
        "writes": [
            {
                "update": {
                    "name": name,
                    "fields": {
                        "months": {
                            "mapValue": {
                                "fields": {
                                    k: {"doubleValue": float(v)} for k, v in months.items()
                                }
                            }
                        }
                    },
                },
                "updateTransforms": [
                    {"fieldPath": "updatedAt", "setToServerValue": "REQUEST_TIME"}
                ],
            }
        ]
    }


def set_output(name, value):
    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a", encoding="utf-8") as f:
            f.write(f"{name}={value}\n")


def cmd_fetch(path):
    key = os.environ.get("EVDS_API_KEY", "")
    if not key:
        raise SystemExit("EVDS_API_KEY is not set")
    current = read_months(path)
    fetched = parse_evds(fetch_evds(key))
    check_against(current, fetched)
    latest = max(fetched)
    changed = fetched != current
    if changed:
        with open(path, "w", encoding="utf-8") as f:
            f.write(dump(fetched))
    print(f"TÜFE: {len(fetched)} months, latest {latest}" + (" (updated)" if changed else ""))
    set_output("changed", "true" if changed else "false")
    set_output("latest", latest)


def cmd_firestore(path):
    info = json.loads(os.environ["FIREBASE_SERVICE_ACCOUNT"])
    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account

    creds = service_account.Credentials.from_service_account_info(
        info, scopes=["https://www.googleapis.com/auth/datastore"]
    )
    project = info["project_id"]
    months = read_months(path)
    url = (
        f"https://firestore.googleapis.com/v1/projects/{project}"
        "/databases/(default)/documents:commit"
    )
    res = AuthorizedSession(creds).post(url, json=firestore_body(project, months), timeout=60)
    if res.status_code != 200:
        raise SystemExit(f"Firestore write failed: HTTP {res.status_code} {res.text[:500]}")
    print(f"inflation/tufe: {len(months)} months, latest {max(months)}")


def main(argv):
    if len(argv) != 3 or argv[1] not in ("fetch", "firestore"):
        raise SystemExit(__doc__)
    try:
        {"fetch": cmd_fetch, "firestore": cmd_firestore}[argv[1]](argv[2])
    except BadSeries as e:
        raise SystemExit(f"EVDS answer rejected: {e}") from None


if __name__ == "__main__":
    main(sys.argv)
