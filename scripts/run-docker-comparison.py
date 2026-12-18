"""Run from the project root with Python 3.12+, Docker Desktop and Node."""
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse, io, json, os, secrets, shutil, subprocess, sys, tarfile

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf8")


def stage(src, before):
    if before:
        data = subprocess.check_output(["git", "archive", "66b3c74", "compose.yml",
            "compose.security.yml", "secure-v2/frontend", "secure-v2/backend"])
        with tarfile.open(fileobj=io.BytesIO(data)) as archive:
            archive.extractall(src, filter="data")
    else:
        shutil.copy("compose.hardened.yml", src)
        for service, files in {
            "frontend": "Dockerfile .dockerignore package.json package-lock.json index.html src.jsx vite.config.js nginx.conf",
            "backend": "Dockerfile .dockerignore package.json package-lock.json server.js config/secrets.js",
            "mongo": "init-app.js",
        }.items():
            for name in files.split():
                path = Path("secure-v2", service, name)
                (src / path).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy(path, src / path)
    (src / "terraform").mkdir()
    for path in Path("infrastructure", "before" if before else "after").glob("*.tf"):
        shutil.copy(path, src / "terraform")


def compare(phase, src, validate):
    before = phase == "before"
    stage(src, before)
    reports = ROOT / "security-reports" / phase
    project = "ims-" + secrets.token_hex(6) + "-" + phase
    env = dict(os.environ, JWT_SECRET=secrets.token_hex(32),
               MONGO_URI="mongodb://assessment-db:27017/ims_test", HARDENED_FRONTEND_PORT="18080")
    override = src.parent / "images.json"
    save(override, {"services": {s: {"image": f"secure-ims-{s}:{phase}-scan"}
                                for s in ("frontend", "backend")}})
    compose = ["docker", "compose", "-p", project]
    for file in (["compose.yml", "compose.security.yml"] if before else ["compose.hardened.yml"]):
        compose.extend(["-f", str(src / file)])
    compose.extend(["-f", str(override)])
    subprocess.run([*compose, "config", "--quiet"], env=env, check=True)
    if validate:
        print(phase, "Compose configuration valid")
        return True
    status = {}

    def run(key, command, output=None):
        print(phase, key, flush=True)
        try:
            result = subprocess.run(command, env=env, stdout=subprocess.PIPE if output else None)
            if output and result.stdout:
                output.parent.mkdir(parents=True, exist_ok=True)
                output.write_bytes(result.stdout)
            status[key] = result.returncode
        except OSError as exc:
            status[key] = str(exc)
        save(reports / "docker" / "rerun-exit-codes.json", status)
        return status[key] == 0

    run("semgrep", ["docker", "run", "--rm", "--network", "none", "-v", f"{src}:/src:ro",
        "-v", f"{ROOT / 'secure-v2/semgrep-rules'}:/rules:ro", "semgrep/semgrep",
        "semgrep", "scan", "--metrics=off", "--disable-version-check", "--config", "/rules/ims.yml",
        "--json", "/src/secure-v2"], reports / "semgrep/rerun.json")
    if not run("build", [*compose, "build"]):
        return False
    if run("database_image", ["docker", "pull", "mongo:7"]):
        run("trivy", [sys.executable, "scripts/assess-trivy.py", "--phase", phase,
                      "--source", str(src), "--include-database"])
    if not before:
        (src / "scripts").mkdir()
        generator = "scripts/prepare-container-secrets.mjs"
        shutil.copy(generator, src / generator)
        if not run("secrets", ["node", str(src / generator)]):
            return False
    try:
        if not run("start", [*compose, "up", "-d", "--wait", "--wait-timeout", "180"]):
            return False
        lines = subprocess.check_output([*compose, "ps", "--format", "json"], env=env)
        rows = [json.loads(line) for line in lines.splitlines() if line.strip()]
        save(reports / "docker/runtime.json", [{k: row.get(k) for k in
             ("Service", "State", "Health", "Publishers")} for row in rows])
        if not before:
            run("hardening", [shutil.which("pwsh") or "powershell", "-NoProfile", "-File",
                              "scripts/verify-container-hardening.ps1", "-Project", project])
        zap = reports / "zap/rerun"
        zap.mkdir(parents=True, exist_ok=True)
        network = project + ("_default" if before else "_frontend-net")
        run("zap", ["docker", "run", "--rm", "--network", network, "-v", f"{zap}:/zap/wrk:rw",
            "ghcr.io/zaproxy/zaproxy:stable", "zap-baseline.py", "-t", "http://frontend:8080",
            "-J", "zap-report.json", "-r", "zap-report.html", "-I"])
    finally:
        if not run("cleanup", [*compose, "down", "--volumes"]):
            print("Check remaining test resources for", project, file=sys.stderr)
    return all(code == 0 for code in status.values())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validate", action="store_true", help="Render both configurations without starting Docker services")
    args = parser.parse_args()
    if not args.validate and subprocess.run(["docker", "info", "--format", "{{.ServerVersion}}"]).returncode:
        sys.exit("Docker engine unavailable. Existing reports preserved.")
    success = True
    for phase in ("before", "after"):
        with TemporaryDirectory(prefix="ims-test-") as temp:
            src = Path(temp) / "source"
            src.mkdir()
            success &= compare(phase, src, args.validate)
    sys.exit(0 if success else 1)
