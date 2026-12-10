"""Read TruffleHog JSON Lines and emit only safe finding metadata."""
import json
import re
import sys

findings = []
for line in sys.stdin:
    if not line.strip():
        continue
    record = json.loads(line)
    if record.get("Verified") is not True:
        raise ValueError("Unexpected record in verified-results stream")
    metadata = record.get("SourceMetadata", {}).get("Data", {})
    location = metadata.get("Git") or metadata.get("Filesystem") or {}
    commit = location.get("commit")
    detector_id = record.get("DetectorType")
    detector = record.get("DetectorName")
    line_number = location.get("line")
    findings.append({
        "scan": sys.argv[1],
        "verified": True,
        "detector_id": detector_id if type(detector_id) is int else None,
        "detector": detector if isinstance(detector, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,80}", detector) else None,
        "commit": commit if isinstance(commit, str) and re.fullmatch(r"[a-f0-9]{40,64}", commit) else None,
        "line": line_number if type(line_number) is int else None,
    })
json.dump(findings, sys.stdout)
