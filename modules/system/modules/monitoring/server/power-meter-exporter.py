"""The power meter's numbers, per device and at the right price, from its annotations in Grafana (tags `device` and `price`).

Grafana uses this as a Prometheus data source, for what PromQL can't do: measure over ranges that are themselves data.
It answers instant queries of the form

    device_used{device=~"()", price="0.30"}[86400s]

at the end of the dashboard's time range: `device_` is one result per device over its measurements within that range,
`total_` is a single one, of the selected devices together, or of the whole range when none is (`()`). Any other query gets the
current time: the dashboard needs it to read /metrics as of now while it shows a past range.

/metrics has the annotations themselves, for the graphs.
"""

import base64
import json
import math
import os
import re
import threading
import time
import traceback
from collections import defaultdict
from functools import lru_cache
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlencode, urlsplit
from urllib.request import Request, urlopen

GRAFANA = os.environ["GRAFANA_URL"]
PROMETHEUS = os.environ["PROMETHEUS_URL"]
PASSWORD_FILE = os.environ["GRAFANA_PASSWORD_FILE"]
DASHBOARD = os.environ["DASHBOARD"]
SCRAPE_INTERVAL = int(os.environ["SCRAPE_INTERVAL"])
PORT = int(os.environ["PORT"])

WATTS = "power_meter_watts"
ENERGY = "power_meter_energy_watt_seconds_total"
QUERY = re.compile(r'(device|total)_(\w+)\{device=~"([^"]*)", price="([^"]*)"\}\[(\d+)s\]')


def fetch(url, parameters, headers={}):
    with urlopen(Request(f"{url}?{urlencode(parameters)}", headers=headers), timeout=20) as response:
        return json.load(response)


def annotations(tag):
    with open(PASSWORD_FILE, encoding="utf-8") as f:
        login = base64.b64encode(f"admin:{f.read().strip()}".encode()).decode()
    return fetch(
        f"{GRAFANA}/api/annotations",
        {"dashboardUID": DASHBOARD, "tags": tag, "limit": 1000},
        {"Authorization": f"Basic {login}"},
    )


def over(function, metric, start, end):
    """`function` over the metric from start to end (ms), None without data."""
    seconds = round((end - start) / 1000)
    if seconds < 1:
        return None
    result = fetch(
        f"{PROMETHEUS}/api/v1/query",
        {"query": f"sum({function}({metric}[{seconds}s]))", "time": end / 1000},
    )["data"]["result"]
    return float(result[0]["value"][1]) if result else None


def price_marks():
    marks = []
    for a in annotations("price"):
        try:
            price = float(a["text"].strip().replace(",", "."))
        except ValueError:
            continue
        if math.isfinite(price):
            marks.append((a["id"], a["time"], a["timeEnd"], price))
    return marks


def split(start, end, prices):
    """The parts of a range with one price each (None: not marked). Where two overlap, the higher counts."""
    edges = {start, end} | {t for _, s, e, _ in prices for t in (s, e) if start < t < end}
    edges = sorted(edges)
    for s, e in zip(edges, edges[1:]):
        yield s, e, max((p for _, ps, pe, p in prices if ps <= s and pe >= e), default=None)


def device_marks():
    for a in annotations("device"):
        # Grafana's queries can't select a name with a double quote or a backslash.
        name = a["text"].strip().replace('"', "'").replace("\\", "/")
        if name:
            yield a["id"], a["time"], a["timeEnd"], name


def metrics():
    samples = []
    for id, start, end, price in price_marks():
        for name, value in (("start", start), ("end", end), ("per_kwh", price)):
            samples.append((f"price_{name}", {"id": id}, value))
    for id, start, end, device in device_marks():
        for name, value in (("start", start), ("end", end)):
            samples.append((f"device_{name}", {"id": id, "device": device}, value))

    # One metric's samples belong together; JSON escapes a label's value as Prometheus does.
    lines = [
        f"power_meter_{name}{{{','.join(f'{k}={json.dumps(str(v), ensure_ascii=False)}' for k, v in labels.items())}}} {value}"
        for name, labels, value in sorted(samples, key=lambda sample: sample[0])
    ]
    return "".join(f"{line}\n" for line in lines)


class Measurements:
    """Everything drawn within `ranges`, [(start, end)] in ms."""

    def __init__(self, ranges):
        self.ranges = [r for r in ranges if over("count_over_time", WATTS, *r)]

    def each(self, function):
        return [over(function, WATTS, *r) for r in self.ranges]

    def hours(self, _):
        return sum(self.each("count_over_time")) * SCRAPE_INTERVAL / 3600

    def average(self, _):
        return sum(self.each("sum_over_time")) / sum(self.each("count_over_time"))

    def lowest(self, _):
        return min(self.each("min_over_time"))

    def highest(self, _):
        return max(self.each("max_over_time"))

    def used(self, _):
        return sum(over("increase", ENERGY, *r) or 0 for r in self.ranges) / 3.6e6

    def cost(self, default):
        prices = price_marks()
        return sum(
            (over("increase", ENERGY, s, e) or 0) / 3.6e6 * (default if price is None else price)
            for r in self.ranges
            for s, e, price in split(*r, prices)
        )

    def year(self, _):
        # Average watts to kWh per year: 8766 h / 1000.
        return self.average(None) * 8.766

    def year_cost(self, default):
        # At the average price paid.
        used = self.used(None)
        return self.cost(default) / used * self.year(None) if used else 0


COLUMNS = {"hours", "average", "lowest", "highest", "used", "cost", "year", "year_cost"}
lock = threading.Lock()


@lru_cache(maxsize=256)
def evaluate(per, column, device, default, start, end, tick):
    """[(labels, value)]; `tick` is the time, so that a cached answer doesn't outlive a refresh."""
    if column not in COLUMNS:
        raise ValueError(f"unknown number {column}")
    if per == "total" and device == "()":
        ranges = {"": [(start, end)]}
    else:
        ranges = defaultdict(list)
        for _, s, e, name in device_marks():
            s, e = max(s, start), min(e, end)
            if s < e and (device == "()" or re.fullmatch(device, name)):
                ranges[name if per == "device" else ""].append((s, e))
    results = []
    for name, of_device in sorted(ranges.items()):
        measurements = Measurements(of_device)
        if measurements.ranges:
            labels = {"device": name} if per == "device" else {}
            results.append((labels, getattr(measurements, column)(default)))
    return results


def answer(query, at):
    match = QUERY.fullmatch(query.strip())
    if not match:
        now = time.time()
        return [{"metric": {}, "value": [now, str(now)]}]
    per, column, device, default, seconds = match.groups()
    end = min(at, time.time())
    start = at - int(seconds)
    with lock:
        results = evaluate(
            per, column, device, float(default.replace(",", ".")), round(start) * 1000, round(end) * 1000, time.time() // 5
        )
    return [{"metric": labels, "value": [at, str(value)]} for labels, value in results]


class Handler(BaseHTTPRequestHandler):
    def do_GET(self, body=""):
        url = urlsplit(self.path)
        try:
            if url.path == "/metrics":
                self.reply(200, "text/plain; version=0.0.4; charset=utf-8", metrics())
            elif url.path == "/api/v1/query":
                parameters = {k: v[0] for k, v in parse_qs(f"{url.query}&{body}").items()}
                result = answer(parameters.get("query", ""), float(parameters.get("time", time.time())))
                data = {"resultType": "vector", "result": result}
                self.reply(200, "application/json", json.dumps({"status": "success", "data": data}))
            else:
                self.reply(404, "text/plain", "not found\n")
        except Exception as e:
            # Shows as an error in the panel, or as a target that is down.
            traceback.print_exc()
            error = {"status": "error", "errorType": "execution", "error": f"power-meter-exporter: {e}"}
            self.reply(500, "application/json", json.dumps(error))

    def do_POST(self):
        self.do_GET(self.rfile.read(int(self.headers.get("Content-Length", 0))).decode())

    def reply(self, status, content_type, body):
        body = body.encode()
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
