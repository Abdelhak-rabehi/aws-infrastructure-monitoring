"""Contrôles locaux à lancer depuis ansible/ avec l'inventaire fictif."""
import json
import subprocess
from pathlib import Path

import yaml
from jinja2 import Environment, StrictUndefined


def check(ok, message):
    if not ok:
        raise SystemExit(message)


inv = json.loads(subprocess.check_output(
    ["ansible-inventory", "-i", "inventory.example.yml", "--list"], text=True
))
groups = {g: inv.get(g, {}).get("hosts", []) for g in ("webservers", "monitoring")}
check(sorted(groups["webservers"]) == ["web01", "web02"]
      and groups["monitoring"] == ["monitor01"], "Groupes ou hôtes fictifs incorrects")
hosts = inv["_meta"]["hostvars"]
src = Path("roles/prometheus/templates/prometheus.yml.j2").read_text()
check(src.strip(), "Le modèle prometheus.yml.j2 est vide")
env = Environment(undefined=StrictUndefined, trim_blocks=True)
rendered = env.from_string(src).render(groups=groups, hostvars=hosts)
config = yaml.safe_load(rendered) or {}
jobs = [job for job in config.get("scrape_configs", []) if job["job_name"] == "node-exporter"]
check(len(jobs) == 1, "Le job node-exporter est absent ou dupliqué")
actual = [(item["labels"]["server"], target)
          for item in jobs[0]["static_configs"] for target in item["targets"]]
expected = [(name, hosts[name]["private_ip"] + ":9100") for name in groups["webservers"]]
expected.append(("monitor01", "127.0.0.1:9100"))
check(sorted(actual) == sorted(expected), "Cibles Node Exporter incorrectes")
folder = Path("roles/grafana/files")
dashboard = json.loads((folder / "aws-ec2.json").read_text())
sources = yaml.safe_load((folder / "prometheus.yml").read_text())["datasources"]
uids = {s["uid"] for s in sources if s["type"] == "prometheus"}
panels = dashboard.get("panels", [])
check(panels and all(p.get("datasource", {}).get("uid") in uids for p in panels),
      "Vérifier les panneaux et leur source Prometheus")
print(f"{len(actual)} cibles et {len(panels)} panneaux vérifiés")
