"""What TrueNAS' reporting doesn't push (pools, disk temperatures, its own alerts), from its API as Prometheus metrics.

Polls every INTERVAL seconds rather than on each scrape: reading the disks' temperatures runs smartctl on the NAS.
Serves the last poll's values; truenas_up says whether that poll worked.
"""

import json
import os
import time

from prometheus_client import start_http_server
from prometheus_client.core import REGISTRY, GaugeMetricFamily
from websockets.sync.client import connect

URL = os.environ["TRUENAS_URL"]
API_KEY_FILE = os.environ["TRUENAS_API_KEY_FILE"]
INTERVAL = int(os.environ.get("INTERVAL", "300"))
PORT = int(os.environ["PORT"])


def query():
    with open(API_KEY_FILE, encoding="utf-8") as f:
        api_key = f.read().strip()

    with connect(URL, open_timeout=30) as ws:
        ids = iter(range(1, 1_000_000))

        def call(method, *params):
            request_id = next(ids)
            ws.send(json.dumps({"jsonrpc": "2.0", "id": request_id, "method": method, "params": list(params)}))
            while True:
                response = json.loads(ws.recv(timeout=120))
                if response.get("id") == request_id:
                    if "error" in response:
                        raise RuntimeError(f"{method}: {response['error']}")
                    return response["result"]

        if not call("auth.login_with_api_key", api_key):
            raise RuntimeError("the API key was refused")

        pools = call("pool.query")
        # The root datasets: what can still be stored, after parity.
        datasets = {
            d["name"]: d
            for d in call(
                "pool.dataset.query",
                [["name", "in", [p["name"] for p in pools]]],
                {"select": ["name", "used", "available"]},
            )
        }
        disks = call("disk.query", [], {"select": ["name", "serial", "model", "type"]})
        temperatures = call("disk.temperatures")
        alerts = call("alert.list")

    families = []

    def family(name, documentation, labels):
        metric = GaugeMetricFamily(name, documentation, labels=labels)
        families.append(metric)
        return metric

    healthy = family("truenas_pool_healthy", "1 if ZFS reports the pool healthy.", ["pool"])
    status = family("truenas_pool_status", "The pool's state (ONLINE, DEGRADED, ...), as a label.", ["pool", "status"])
    size = family("truenas_pool_size_bytes", "The pool's raw size, parity included (zpool list).", ["pool"])
    allocated = family("truenas_pool_allocated_bytes", "Raw space in use, parity included; TrueNAS' capacity alerts use this.", ["pool"])
    used = family("truenas_pool_used_bytes", "Space the root dataset uses, after parity.", ["pool"])
    available = family("truenas_pool_available_bytes", "Space the root dataset can still store, after parity.", ["pool"])
    scrub_end = family("truenas_pool_scrub_end_timestamp_seconds", "When the last finished scrub ended.", ["pool"])
    scrub_errors = family("truenas_pool_scrub_errors", "Errors the last scrub found.", ["pool"])

    for pool in pools:
        name = pool["name"]
        healthy.add_metric([name], 1 if pool["healthy"] else 0)
        status.add_metric([name, pool["status"]], 1)
        size.add_metric([name], pool["size"])
        allocated.add_metric([name], pool["allocated"])
        if name in datasets:
            used.add_metric([name], datasets[name]["used"]["parsed"])
            available.add_metric([name], datasets[name]["available"]["parsed"])
        scan = pool.get("scan") or {}
        if scan.get("function") == "SCRUB" and scan.get("state") == "FINISHED" and scan.get("end_time"):
            scrub_end.add_metric([name], scan["end_time"]["$date"] / 1000)
            scrub_errors.add_metric([name], scan["errors"])

    temperature = family(
        "truenas_disk_temperature_celsius", "The disk's temperature.", ["disk", "serial", "model", "type"]
    )
    for disk in disks:
        if temperatures.get(disk["name"]) is not None:
            temperature.add_metric(
                [disk["name"], disk["serial"], disk["model"], disk["type"]], temperatures[disk["name"]]
            )

    # One series per alert TrueNAS shows (not dismissed), its text as a label: SMART failures and the like arrive here.
    alert = family("truenas_alert", "An active TrueNAS alert.", ["level", "klass", "message"])
    for a in alerts:
        if not a["dismissed"]:
            alert.add_metric([a["level"], a["klass"], a["formatted"][:300]], 1)

    return families


class Collector:
    def __init__(self):
        self.families = []
        self.up = 0
        self.last_success = 0

    def poll(self):
        while True:
            try:
                self.families = query()
                self.up = 1
                self.last_success = time.time()
            except Exception as error:
                print(f"poll failed: {error!r}", flush=True)
                self.up = 0
            time.sleep(INTERVAL)

    def collect(self):
        yield GaugeMetricFamily("truenas_up", "1 if the last poll of the TrueNAS API worked.", value=self.up)
        yield GaugeMetricFamily(
            "truenas_last_success_timestamp_seconds", "When a poll last worked.", value=self.last_success
        )
        yield from self.families


collector = Collector()
REGISTRY.register(collector)
start_http_server(PORT)
collector.poll()
