"""Read-only Prowler snapshot using the local audit SSO profile."""
import csv
import datetime
import json
import os
from pathlib import Path
import subprocess
import sys
from collections import Counter

PROFILE = "prowler-audit"
IMAGE = "prowlercloud/prowler:stable"
ROOT = Path(__file__).resolve().parents[1]


def main(phase):
    aws = ["aws", "--profile", PROFILE, "--no-cli-pager"]
    role = subprocess.check_output([*aws, "configure", "get", "sso_role_name"], text=True).strip()
    if role != "ProwlerAudit":
        sys.exit("Expected the ProwlerAudit SSO role. Check your audit profile.")
    if phase == "--validate":
        print("Audit profile configured. No AWS login or Docker connection attempted.")
        return
    if phase not in ("before", "after"):
        sys.exit("Choose before or after.")
    subprocess.run(["docker", "info", "--format", "{{.ServerVersion}}"], check=True)
    subprocess.run(["docker", "pull", IMAGE], check=True)
    image_id = subprocess.check_output(
        ["docker", "image", "inspect", "--format", "{{.Id}}", IMAGE], text=True
    ).strip()
    print("Prowler image", image_id, flush=True)
    subprocess.run([*aws, "sso", "login"], check=True)
    identity = json.loads(subprocess.check_output([*aws, "sts", "get-caller-identity", "--output", "json"]))
    if ":assumed-role/AWSReservedSSO_ProwlerAudit_" not in identity["Arn"]:
        sys.exit("Unexpected account role. Stopping.")
    print(f"Account {identity['Account']} / {role} / ap-south-1 / {phase}")
    if input("Confirm this is your intended AWS account. Type YES to scan: ").strip() != "YES":
        sys.exit("Cancelled.")
    creds = json.loads(subprocess.check_output([*aws, "configure", "export-credentials", "--format", "process"]))
    env = dict(os.environ, AWS_ACCESS_KEY_ID=creds["AccessKeyId"],
               AWS_SECRET_ACCESS_KEY=creds["SecretAccessKey"], AWS_SESSION_TOKEN=creds["SessionToken"])
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    directory = ROOT / "security-reports" / phase / "prowler" / "private" / stamp
    directory.mkdir(parents=True)
    print("Private AWS reports:", directory, flush=True)
    code = subprocess.run(["docker", "run", "--rm", "-e", "AWS_ACCESS_KEY_ID",
        "-e", "AWS_SECRET_ACCESS_KEY", "-e", "AWS_SESSION_TOKEN",
        "-v", f"{directory}:/home/prowler/output", image_id, "aws", "-f", "ap-south-1",
        "-s", "iam", "s3", "ec2", "vpc", "cloudwatch", "cloudtrail",
        "-M", "csv", "html", "json-ocsf", "-o", "/home/prowler/output"], env=env).returncode
    if code not in (0, 3):
        sys.exit(f"Prowler returned {code}. Review partial reports.")
    counts = Counter()
    for file in directory.glob("*.csv"):
        with file.open(encoding="utf-8-sig", newline="") as stream:
            delimiter = ";" if ";" in stream.readline() else ","
            stream.seek(0)
            counts.update(row["STATUS"] for row in csv.DictReader(stream, delimiter=delimiter))
    if not counts:
        sys.exit("No CSV findings available. Check scanner output and audit permissions.")
    print("Reported statuses:", dict(counts))
    (directory / "summary.json").write_text(json.dumps(
        dict(phase=phase, utc=stamp, region="ap-south-1", image=IMAGE, image_id=image_id, exit_code=code,
             statuses=dict(counts)), indent=2), encoding="utf8")
    print("Check scanner errors for missing permissions. Run aws-logout.cmd when finished.")


if __name__ == "__main__":
    try:
        main(sys.argv[1])
    except subprocess.CalledProcessError as error:
        sys.exit(f"{error.cmd[0]} failed with exit code {error.returncode}.")
