#!/usr/bin/env python3
"""Build a reproducibility manifest with versions, checksums and the seed."""

import hashlib
import os
import platform
from datetime import datetime

PROJECT_ROOT = os.environ["PROJECT_ROOT"]
RAW_DIR = os.path.join(PROJECT_ROOT, "data", "raw", "isolates")
RESULTS_DIR = os.path.join(PROJECT_ROOT, "results", "reproducible")
ENV_DIR = os.path.join(PROJECT_ROOT, "env")


def sha256_of(path):
    digest = hashlib.sha256()
    with open(path, "rb") as fh:
        for block in iter(lambda: fh.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def list_files(directory, suffix=None):
    if not os.path.isdir(directory):
        return []
    files = []
    for name in sorted(os.listdir(directory)):
        path = os.path.join(directory, name)
        if os.path.isfile(path) and (suffix is None or name.endswith(suffix)):
            files.append(path)
    return files


lines = []
lines.append("AMR One Health reproducibility manifest")
lines.append("generated_at\t%s" % datetime.now().isoformat(timespec="seconds"))
lines.append("random_seed\t%s" % os.environ.get("RANDOM_SEED", ""))
lines.append("python\t%s" % platform.python_version())
lines.append("platform\t%s" % platform.platform())
lines.append("")

version_file = os.path.join(ENV_DIR, "tool_versions.txt")
if os.path.isfile(version_file):
    lines.append("tool versions")
    with open(version_file) as fh:
        lines.extend(fh.read().splitlines())
    lines.append("")

lines.append("input checksums")
for path in list_files(RAW_DIR, ".fna"):
    lines.append("%s\t%s" % (os.path.basename(path), sha256_of(path)))
lines.append("")

lines.append("output checksums")
for path in list_files(RESULTS_DIR):
    lines.append("%s\t%s" % (os.path.basename(path), sha256_of(path)))

manifest_path = os.path.join(RESULTS_DIR, "manifest.txt")
with open(manifest_path, "w") as fh:
    fh.write("\n".join(lines) + "\n")

analysis_table = os.path.join(RESULTS_DIR, "analysis_table.tsv")
if os.path.isfile(analysis_table):
    with open(os.path.join(RESULTS_DIR, "repro_hash.txt"), "w") as fh:
        fh.write(sha256_of(analysis_table) + "\n")

print("manifest written to %s" % manifest_path)
