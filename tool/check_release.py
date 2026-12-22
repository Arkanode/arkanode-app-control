"""Check repository links and version agreement without downloading dependencies."""
import os
import re
import subprocess
from pathlib import Path
from urllib.parse import unquote, urlsplit

os.chdir(Path(__file__).resolve().parents[1])
files = set(subprocess.check_output(
    ["git", "ls-files", "-co", "--exclude-standard", "-z"], text=True
).strip("\0").split("\0"))
errors = []
links = 0


def headings(path):
    for line in Path(path).read_text().splitlines():
        if line.startswith("#"):
            yield re.sub(r"[^\w -]", "", line.lstrip("# ").lower()).replace(" ", "-")


for path in sorted(files):
    if not path.endswith(".md"):
        continue
    for target in re.findall(r'(?:\]\(|\bsrc=")([^\s")]+)', Path(path).read_text()):
        url = urlsplit(target)
        if url.scheme or url.netloc:
            continue
        links += 1
        dest = os.path.normpath(os.path.join(os.path.dirname(path), unquote(url.path))) if url.path else path
        if dest not in files and not any(f.startswith(dest + "/") for f in files):
            errors.append(f"{path} links to missing {target}")
        elif url.fragment and dest.endswith(".md") and unquote(url.fragment) not in headings(dest):
            errors.append(f"{path} links to missing heading {target}")

sdk = Path("packages/arkanode_app_control")
admin = Path("apps/admin")
version = re.search(r"^version: (\d+\.\d+\.\d+)$", (sdk / "pubspec.yaml").read_text(), re.M)[1]
if not re.search(rf"^version: {re.escape(version)}\+[1-9]\d*$", (admin / "pubspec.yaml").read_text(), re.M):
    errors.append("Console and SDK version mismatch")
for app in (admin, sdk / "example"):
    lock = (app / "pubspec.lock").read_text()
    entry = re.search(r"^  arkanode_app_control:\n((?:    .*\n)+)", lock, re.M)
    if not entry or f'    version: "{version}"' not in entry[1].splitlines():
        errors.append(f"{app} must lock SDK {version}")
for module in (admin, sdk):
    if (module / "LICENSE").read_bytes() != Path("LICENSE").read_bytes():
        errors.append(f"License mismatch in {module}")
for log in (Path("CHANGELOG.md"), sdk / "CHANGELOG.md"):
    if not re.search(rf"^## {re.escape(version)}( |$)", log.read_text(), re.M):
        errors.append(f"{log} is missing {version}")
if f"docs/release-{version}.md" not in files:
    errors.append(f"Missing release notes for {version}")
if errors:
    raise SystemExit("\n".join(errors))
print(f"Verified {links} local references, licenses, release notes and versions for {version}")
