"""Minimal UN Comtrade client built only from the Python standard library.

The client supports the authenticated endpoint when COMTRADE_API_KEY is set
and falls back to the public preview endpoint otherwise. Reference tables
provide the M49 to ISO3 country mapping because preview records do not carry
country descriptions.
"""
import json
import os
import time
import urllib.error
import urllib.parse
import urllib.request


def load_simple_conf(path):
    """Parse the simple KEY=VALUE lines used by the trade configuration."""
    conf = {}
    with open(path, encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            conf[key.strip()] = value.strip().strip('"')
    return conf


class QuotaExceededError(RuntimeError):
    """Raised when the server reports that the calling quota is exhausted."""


def http_get_json(url, headers=None, max_attempts=8):
    """GET a JSON document with backoff that honours rate-limit responses."""
    request = urllib.request.Request(url, headers=headers or {})
    last_error = None
    for attempt in range(max_attempts):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            last_error = exc
            # A quota error does not recover within a run, so stop retrying and
            # let the caller preserve the records already fetched.
            if exc.code == 403 and "quota" in str(exc).lower():
                raise QuotaExceededError(str(exc))
            # A 429 response may carry an explicit Retry-After delay.
            retry_after = exc.headers.get("Retry-After") if exc.headers else None
            if retry_after and retry_after.isdigit():
                wait = int(retry_after)
            else:
                wait = min(60, 2 ** attempt) if exc.code == 429 else 2 ** attempt
            time.sleep(wait)
        except (urllib.error.URLError, TimeoutError) as exc:
            last_error = exc
            time.sleep(2 ** attempt)
    raise RuntimeError("GET failed after %d attempts: %s (%s)" %
                       (max_attempts, url, last_error))


class ComtradeClient:
    def __init__(self, api_base, reference_dir):
        self.api_base = api_base.rstrip("/")
        self.reference_dir = reference_dir
        self.subscription_key = os.environ.get("COMTRADE_API_KEY", "").strip()
        os.makedirs(reference_dir, exist_ok=True)

    @property
    def authenticated(self):
        return bool(self.subscription_key)

    def _headers(self):
        if self.subscription_key:
            return {"Ocp-Apim-Subscription-Key": self.subscription_key}
        return {}

    def _reference(self, filename):
        path = os.path.join(self.reference_dir, filename)
        if not os.path.exists(path):
            url = "%s/files/v1/app/reference/%s" % (self.api_base, filename)
            document = http_get_json(url)
            with open(path, "w", encoding="utf-8") as handle:
                json.dump(document, handle)
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)["results"]

    def country_maps(self):
        """Return M49 to ISO3 and M49 to name maps across partner areas."""
        iso_map = {}
        name_map = {}
        for row in self._reference("partnerAreas.json"):
            code = int(row["PartnerCode"])
            iso_map[code] = row.get("PartnerCodeIsoAlpha3") or ""
            name_map[code] = row.get("PartnerDesc") or row.get("text") or ""
        return iso_map, name_map

    def _build_url(self, params):
        encoded = urllib.parse.urlencode(params)
        if self.subscription_key:
            return "%s/data/v1/get/C/A/HS?%s" % (self.api_base, encoded)
        return "%s/public/v1/preview/C/A/HS?%s" % (self.api_base, encoded)

    def query(self, reporter, year, cmd_code, flow, max_records):
        """Query one reporter, year and commodity heading for all partners."""
        params = {
            "reporterCode": reporter,
            "period": year,
            "cmdCode": cmd_code,
            "flowCode": flow,
            "maxRecords": max_records,
        }
        document = http_get_json(self._build_url(params),
                                 headers=self._headers())
        return document.get("data", [])

    def query_batch(self, reporters, year, cmd_code, flow, max_records):
        """Query several reporters in one authenticated call."""
        params = {
            "reporterCode": ",".join(str(code) for code in reporters),
            "period": year,
            "cmdCode": cmd_code,
            "flowCode": flow,
            "maxRecords": max_records,
        }
        document = http_get_json(self._build_url(params),
                                 headers=self._headers())
        return document.get("data", [])
