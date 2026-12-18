"""Export the Compose images and generate sanitized Trivy evidence from Docker."""
import argparse
import csv
import json
import subprocess
from collections import Counter
from datetime import date
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
REPORTS = ROOT / "security-reports" / "after" / "trivy" / "current"
TRIVY = "aquasec/trivy:latest"
SEVERITIES = ("Critical", "High", "Medium", "Low", "Unknown")
IMAGES = {
    "frontend": ("secure-ims-frontend:local", "nginxinc/nginx-unprivileged:stable-alpine"),
    "backend": ("secure-ims-backend:local", "node:22-bookworm-slim"),
}
TARGETS = {
    "frontend": "Frontend image",
    "backend": "Backend image",
    "filesystem": "Project filesystem",
}
DETAIL_FIELDS = (
    "Component", "Package", "CVE ID", "Severity", "CVSS Score",
    "Installed Version", "Fixed Version", "Description", "Recommended Remediation",
)


def docker(*args):
    result = subprocess.run(
        ["docker", *map(str, args)], cwd=ROOT, capture_output=True,
        encoding="utf-8", errors="replace",
    )
    if result.returncode:
        # Scan output can include sensitive match data. Keep stdout and stderr private.
        raise RuntimeError(f"docker {args[0]} exited with code {result.returncode}")
    return result.stdout


def trivy(*args, mounts=()):
    bindings = [option for mount in mounts for option in ("--mount", mount)]
    return docker(
        "run", "--rm", "-v", "trivy-cache:/root/.cache/",
        "-e", "TRIVY_DISABLE_TELEMETRY=true", "-e", "TRIVY_SKIP_VERSION_CHECK=true",
        *bindings, TRIVY, *args,
    )


def sanitize(report):
    for result in report.get("Results") or []:
        result["Secrets"] = [
            {key: finding.get(key) for key in ("RuleID", "Severity", "Category", "StartLine", "EndLine")}
            for finding in result.get("Secrets") or []
        ]
        result["Misconfigurations"] = [
            {key: finding.get(key) for key in ("ID", "AVDID", "Severity", "Status", "Type")}
            for finding in result.get("Misconfigurations") or []
        ]
    return report


def vulnerability_rows(name, report):
    for result in report.get("Results") or []:
        component = f"{TARGETS[name]} / {result.get('Class', 'unknown')} / {result['Target']}"
        for vulnerability in result.get("Vulnerabilities") or []:
            severity = vulnerability.get("Severity", "UNKNOWN").title()
            source = vulnerability.get("SeveritySource")
            scores = vulnerability.get("CVSS") or {}
            score_sources = dict.fromkeys([source, "nvd", *sorted(scores)])
            score = ""
            for vendor in score_sources:
                rating = scores.get(vendor) or {}
                value = rating.get("V3Score") or rating.get("V2Score")
                if value:
                    score = f"{value} ({vendor})"
                    break
            fixed = vulnerability.get("FixedVersion") or ""
            remediation = (
                f"Update to a compatible fixed version ({fixed}) and rescan."
                if fixed else "Check vendor status, assess exposure, and track a fix."
            )
            yield (
                component, vulnerability["PkgName"], vulnerability["VulnerabilityID"],
                severity if severity in SEVERITIES else "Unknown", score,
                vulnerability.get("InstalledVersion", ""), fixed,
                vulnerability.get("Description") or vulnerability.get("Title") or "",
                remediation,
            )


def write_csv(name, columns, rows):
    with (REPORTS / name).open("w", encoding="utf-8", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(columns)
        for row in rows:
            # Spreadsheet programs can interpret finding text as a formula.
            writer.writerow([
                "'" + value if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@"))
                else value for value in row
            ])


def write_reports(name, report, rows):
    (REPORTS / f"{name}.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    lines = [TARGETS[name], "Package | Advisory | Severity | CVSS | Installed | Fixed"]
    lines.extend(" | ".join(map(str, row[1:7])) for row in rows)
    if not rows:
        lines.append("No vulnerability records.")
    for result in report.get("Results") or []:
        for finding in result.get("Secrets") or []:
            lines.append(f"Secret | {result['Target']} | {finding['RuleID']} | {finding['Severity']} | line {finding['StartLine']}")
        for finding in result.get("Misconfigurations") or []:
            lines.append(f"Misconfiguration | {result['Target']} | {finding['ID']} | {finding['Severity']} | {finding['Status']}")
    (REPORTS / f"{name}.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def scan(name, archive_dir, source=ROOT):
    severity = ",".join(level.upper() for level in SEVERITIES)
    if name == "filesystem":
        exclusions = (
            ".git", "**/.git", "**/node_modules", "**/dist", "**/build",
            "**/.terraform", "security-reports", ".scan-tmp", "secrets/hardened", "secrets/.hardened-*",
        )
        skip = [item for directory in exclusions for item in ("--skip-dirs", directory)]
        raw = trivy(
            "fs", "--quiet", "--scanners", "vuln,secret,misconfig", "--format", "json",
            "--severity", severity, *skip, "--skip-files", "**/*.tar", "--skip-files",
            "**/*.tar.gz", "/workspace", mounts=(f"type=bind,src={source},dst=/workspace,readonly",),
        )
        return sanitize(json.loads(raw)), ""
    image, base = IMAGES[name]
    image_id = docker("image", "inspect", "--format", "{{.Id}}", image).strip()
    archive = f"{name}.tar"
    docker("save", "--output", archive_dir / archive, image)
    raw = trivy(
        "image", "--quiet", "--scanners", "vuln", "--severity", severity,
        "--format", "json", "--input", f"/exports/{archive}",
        mounts=(f"type=bind,src={archive_dir},dst=/exports,readonly",),
    )
    return json.loads(raw), f"{image} ({image_id}), runtime base {base}"


def main():
    global REPORTS
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--phase", choices=("before", "after"), help="Scan the isolated comparison images.")
    parser.add_argument("--source", type=Path, help="Directory containing only the matching comparison sources.")
    parser.add_argument("--include-database", action="store_true", help="Scan the disposable assessment MongoDB image.")
    args = parser.parse_args()
    if args.phase:
        if not args.source or not args.source.is_dir():
            parser.error("--phase requires a matching --source directory")
        REPORTS = ROOT / "security-reports" / args.phase / "trivy" / "rerun"
        for service in ("frontend", "backend"):
            IMAGES[service] = (f"secure-ims-{service}:{args.phase}-scan", IMAGES[service][1])
    if args.include_database:
        IMAGES["database"] = ("mongo:7", "mongo:7")
        TARGETS["database"] = "Database image"
    REPORTS.mkdir(parents=True, exist_ok=True)
    for filename in [
        *(f"{name}.{extension}" for name in TARGETS for extension in ("json", "txt")),
        "vulnerability-summary.csv", "vulnerability-details.csv", "assessment-report.md", "trivy-version.txt",
    ]:
        (REPORTS / filename).unlink(missing_ok=True)

    versions = []
    preflight = ""
    try:
        docker("pull", TRIVY)
        versions.append("Docker Engine " + docker("version", "--format", "{{.Server.Version}}").strip())
        versions.append(docker("compose", "version").strip())
        trivy("--version")
    except RuntimeError as error:
        preflight = f"Trivy preflight failed: {error}"
        print(preflight)

    summary, details, scope, failures, extras = [], [], [], [], []
    with TemporaryDirectory(prefix="secure-ims-images-") as temp:
        for name, label in TARGETS.items():
            try:
                report, image = scan(name, Path(temp), args.source or ROOT)
                rows = list(vulnerability_rows(name, report))
                write_reports(name, report, rows)
            except (RuntimeError, ValueError, OSError, KeyError) as error:
                reason = str(error) if isinstance(error, RuntimeError) else type(error).__name__
                failures.append(f"{label}: {reason}")
                print(f"{label} scan incomplete: {reason}")
                continue
            counts = Counter(row[3] for row in rows)
            summary.append((label, *(counts[level] for level in SEVERITIES), len(rows)))
            details.extend(rows)
            if image:
                scope.append(image)
            results = report.get("Results") or []
            secrets = sum(len(result.get("Secrets") or []) for result in results)
            failed_checks = sum(
                check.get("Status") == "FAIL" for result in results
                for check in result.get("Misconfigurations") or []
            )
            if name == "filesystem":
                extras.append(f"Filesystem detections: {secrets} potential secrets and {failed_checks} failed configuration checks.")
    try:
        versions.append(trivy("--version").strip())
    except RuntimeError:
        pass
    if versions:
        (REPORTS / "trivy-version.txt").write_text("\n".join(versions) + "\n", encoding="utf-8")
    if not summary:
        sections = [
            "# A2 Container Vulnerability Assessment",
            f"**Inventory Management System | {date.today().isoformat()}**",
            "## Execution status",
            preflight,
            "\n".join(f"- Incomplete: {failure}" for failure in failures),
            "No scan completed. Vulnerability counts, secret counts, configuration findings, and CVSS details remain unavailable.",
        ]
    else:
        write_csv("vulnerability-summary.csv", ("Scanning Target", *SEVERITIES, "Total"), summary)
        write_csv("vulnerability-details.csv", DETAIL_FIELDS, details)
        major = [
            f"- {row[2]} ({row[3]}) in {row[0]} / {row[1]}, installed {row[5]}, fix {row[6] or 'unavailable'}, CVSS {row[4] or 'unreported'}."
            for row in details if row[3] in ("Critical", "High")
        ]
        sections = [
            "# A2 Container Vulnerability Assessment",
            f"**Inventory Management System | {date.today().isoformat()}**",
            "## Objective and scope",
            "Assess known image and dependency vulnerabilities and filesystem secrets and misconfigurations. "
            + ("The scan includes the disposable MongoDB image." if args.include_database
               else "The standard Compose stack connects to an external MongoDB instance."),
            "## Assessment environment",
            "\n".join(f"- {item}" for item in [*versions, *scope]) or "Version or image metadata unavailable.",
            "## Vulnerability summary",
            "| Target | Critical | High | Medium | Low | Unknown | Total |\n| --- | ---: | ---: | ---: | ---: | ---: | ---: |\n"
            + "\n".join("| " + " | ".join(map(str, row)) + " |" for row in summary),
            "Each Trivy Vulnerabilities entry counts once for its reported target and package. "
            "Repeated advisory IDs across packages or targets count separately. Secrets and misconfigurations have separate counts. "
            "Unfixed entries are included.",
            "## Major findings and remediation",
            "\n".join(major) or "No High or Critical entries in the completed scans.",
            "Prioritize compatible fixed versions for High and Critical findings. Review exposure and vendor status when a fix is unavailable. "
            "Confirm suspected secrets privately and revoke genuine exposed credentials.",
            "## Secrets and configuration findings",
            "\n".join(extras) or "Filesystem assessment incomplete.",
            "## Risk assessment and residual risk",
            "Severity and vendor CVSS describe the advisory. Likelihood and impact depend on runtime exposure and package use, "
            "which this scan does not measure.",
            "## Evidence",
            "[Vulnerability summary](vulnerability-summary.csv) and [vulnerability details](vulnerability-details.csv).",
            "\n".join(
                f"- [{name}.json]({name}.json) and [{name}.txt]({name}.txt)"
                for name, label in TARGETS.items() if any(row[0] == label for row in summary)
            ),
            "## Conclusion",
            "\n".join(f"- Incomplete: {failure}" for failure in failures) if failures else "All requested Trivy targets completed.",
        ]
    (REPORTS / "assessment-report.md").write_text("\n\n".join(sections) + "\n", encoding="utf-8")
    return bool(failures)


if __name__ == "__main__":
    raise SystemExit(main())
