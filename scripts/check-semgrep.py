import json
import sys
from pathlib import Path


report = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
findings = report["results"]
blocking = sum(
    finding["extra"]["severity"] in {"ERROR", "HIGH", "CRITICAL"}
    for finding in findings
)
print(f"Semgrep findings: {len(findings)}; blocking: {blocking}")
raise SystemExit(bool(blocking))
