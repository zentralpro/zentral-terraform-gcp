# zentral-terraform-gcp

Terraform modules to deploy Zentral on GCP. `README.md` explains what they
build and how they are released, `CHANGELOG.md` what changed in each release.

`modules/` is what is published. The `examples/` load the modules from this
repository, and are not part of the release.

## Manifest

Each release is published with a JSON file next to it, `modules.zip.json`, a
[`com.zentral.manifest/v1`](https://github.com/zentralpro/zentral-manifest)
manifest, like the zentral-terraform-aws releases: see the zentral-manifest
`SCHEMA.md` for the kinds. `build-manifest.py` builds it with the
zentral-manifest package, so a manifest that breaks a rule of the schema stops
the release.

It reads:

* the identity from git, the modules from `modules/`, and the Terraform floor
  from the highest `required_version` in the modules;

* `com.zentral.manifest.json`, the one part kept by hand: what the images need
  to run with these modules (ztl_admin as a `wheel`, Zentral as `git`). A
  requirement cannot be conditional: when a module needs a newer ztl_admin or
  Zentral, even for an optional feature, raise the floor and say why in its
  `note`, and in the CHANGELOG.

The `manifest` job in the `validate` workflow writes the manifest a release
would publish, on every pull request. It installs the pinned package with
`AWS_ZENTRAL_MANIFEST_INSTALL_ROLE_ARN`. The release uses `AWS_ROLE_ARN`,
which pull requests cannot assume.
