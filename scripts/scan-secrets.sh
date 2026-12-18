#!/usr/bin/env bash
set -euo pipefail
reports=security-reports/after/trufflehog
mkdir -p "$reports"
rm -f "$reports/trufflehog-report.json"
temp_dir=$(mktemp -d)
trap 'rm -rf "$temp_dir"' EXIT
repo_path=$PWD
python_bin=python3
if [[ "${OSTYPE:-}" == msys* ]]; then
  repo_path=$(pwd -W)
  python_bin=python
fi

scan() {
  local source=$1
  shift
  local -a status
  set +e
  MSYS_NO_PATHCONV=1 docker run --rm --mount "type=bind,src=$repo_path,dst=/repo,readonly" \
    -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/repo \
    trufflesecurity/trufflehog:latest \
    "$@" --json --results=verified --fail --no-update 2>/dev/null |
    "$python_bin" scripts/sanitize-trufflehog.py "$source" > "$temp_dir/$source.json"
  status=("${PIPESTATUS[@]}")
  set -e
  if [[ "${status[1]}" != 0 || ( "${status[0]}" != 0 && "${status[0]}" != 183 ) ]]; then
    printf 'TruffleHog %s scan failed (scanner %s, report parser %s).\n' "$source" "${status[@]}" >&2
    return 1
  fi
}

scan history git file:///repo
scan source filesystem --exclude-paths /repo/.github/trufflehog-exclude.txt /repo
"$python_bin" - "$temp_dir" "$reports/trufflehog-report.json" <<'PY'
import json
import sys
from pathlib import Path

directory, report = map(Path, sys.argv[1:])
results = [item for name in ("history", "source")
           for item in json.loads((directory / f"{name}.json").read_text())]
report.write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
print(f"Verified secret findings: {len(results)}")
raise SystemExit(bool(results))
PY
