#!/usr/bin/env python3
"""Write the zentral-terraform-gcp manifest to stdout.

    ./build-manifest.py modules.zip \
        --url s3://zentral-pro-services-artifacts-eu-central-1/zentral-terraform-gcp/v0.5.0/modules.zip

The release is a terraform-modules artifact, published as modules.zip, and the
manifest is published as a sidecar next to it, like the zentral-terraform-aws
release. Most of it is read out of the repository:

* The identity comes from git: the same `git describe` the release workflow
  names the S3 folder with, and the commit.
* The modules are the directories under modules/.
* The archive is modules.zip, at the URL it is published to, with its sha256
  and size, so whoever deploys the modules can check them.
* The Terraform floor comes from the required_version settings.

com.zentral.manifest.json holds the part that cannot be derived: what the
images need to run with these modules, the ztl_admin and the Zentral they
install. Unlike the AWS modules, these modules deploy no lambda archive, so
nothing is embedded.

The requirements are then reduced, as zentral-manifest defines it, so that
each one lists this release as its declarer. A floor on a ref that is not a
release would be ordered through the repository's history, which the GitHub
API answers with GITHUB_TOKEN.

The manifest is built and validated with zentral-manifest, the package that
defines the schema, so a document that breaks one of its rules stops the
release here rather than reaching the bucket.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
from urllib.parse import urlparse

from zentral_manifest import Identity, Manifest, Reference, Requirement, reduce
from zentral_manifest.github import is_ancestor

ROOT = pathlib.Path(__file__).resolve().parent
MODULES = ROOT / "modules"
SOURCE = ROOT / "com.zentral.manifest.json"

REQUIRED_VERSION_RE = re.compile(r'required_version\s*=\s*"([^"]*)"')
FLOOR_RE = re.compile(r">=\s*([0-9]+(?:\.[0-9]+)*)")
REPOSITORY_RE = re.compile(
    r"(?:git@github\.com:|ssh://git@github\.com/|https://github\.com/)([^/]+/[^/]+?)(?:\.git)?/?"
)


def git(*args):
    # In this repository, whatever the working directory: the modules are read
    # from beside this script, so the identity has to come from the same place.
    return subprocess.run(("git", *args), cwd=ROOT, capture_output=True, check=True, text=True).stdout.strip()


def repository():
    # The workflows have GITHUB_REPOSITORY. Everywhere else the origin remote
    # answers it, as an SSH URL as often as not, so normalise to the HTTPS form
    # the manifests are compared on.
    slug = os.environ.get("GITHUB_REPOSITORY")
    if not slug:
        url = git("remote", "get-url", "origin")
        m = REPOSITORY_RE.fullmatch(url)
        if not m:
            raise SystemExit(f"{url} is not a GitHub repository URL")
        slug = m.group(1)
    return f"https://github.com/{slug}"


def modules():
    return sorted(path.name for path in MODULES.iterdir() if path.is_dir())


def declared():
    """What a deployment of these modules needs beside them, each checked against the schema as it is read."""
    return [Requirement.from_dict(requirement) for requirement in json.loads(SOURCE.read_text()).get("requires", [])]


def terraform_floor():
    """The Terraform floor, as the highest of the ones the modules declare."""
    floors = set()
    for tf in sorted(MODULES.glob("*/*.tf")):
        for constraint in REQUIRED_VERSION_RE.findall(tf.read_text()):
            # Only a single >= floor can be read: another form would be dropped from the manifest.
            m = FLOOR_RE.fullmatch(constraint.strip())
            if not m:
                raise SystemExit(f"{tf.relative_to(ROOT)}: required_version {constraint!r} is not a single >= floor")
            floors.add(m.group(1))
    if not floors:
        return []
    highest = max(floors, key=lambda floor: tuple(int(part) for part in floor.split(".")))
    return [Requirement("tool", name="terraform", min_version=highest, note="Set by required_version in the modules")]


def build(path, url):
    path = pathlib.Path(path)
    if not url.endswith("/" + path.name):
        raise SystemExit(f"{url} does not name {path.name}")
    parts = urlparse(url)
    if parts.scheme != "s3" or not parts.netloc:
        raise SystemExit(f"{url} is not an s3://bucket/key URL")
    data = path.read_bytes()
    identity = Identity("terraform-modules", repository=repository(), ref=git("describe", "--tags"),
                        commit=git("rev-parse", "HEAD"), role="modules")
    archive = Reference(url, media_type="application/zip", sha256=hashlib.sha256(data).hexdigest(), bytes=len(data))
    manifest = Manifest(identity, requires=terraform_floor() + declared(), archive=archive, modules=modules())
    manifest.requires = reduce(manifest, is_ancestor=is_ancestor)
    return manifest.validate()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("path", help="modules.zip, as the release built it")
    parser.add_argument("--url", required=True, help="where modules.zip is published")
    args = parser.parse_args(argv)
    json.dump(build(args.path, args.url).to_dict(), sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
