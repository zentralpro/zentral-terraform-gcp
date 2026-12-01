# Changelog

All notable changes to these modules are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versions follow the git tags (`vX.Y.Z`). Changes before `v0.2.46` are only recorded in the git history.

## [Unreleased]

### Changed

- **Breaking:** all modules now require the `hashicorp/google` provider `~> 8.0`. Before, it was `~> 3.65`, or `~> 5.11` for `modules/project`.
- **Breaking:** all modules now require Terraform or OpenTofu `>= 1.11`.
- `modules/zentral`: the Cloud SQL instance now uses `ssl_mode = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"` instead of `require_ssl = true`, which provider 6.0.1 removed. The GCP API maps the old setting to this same mode, so the instance does not change.
- `modules/zentral`: `project` is now set on every `google_project_iam_member` and `google_project_iam_binding`, as provider 4.0 requires. Its value is the provider project, which provider 3.x used implicitly, so the state does not change.
- `modules/zentral`: Terraform now ignores changes to `enable_dataplex_integration` on the Cloud SQL instance. Provider 3.x did not know this setting, and GCP enables it by default on recently created instances. Each instance keeps its current value.

### Upgrade notes

1. Run `terraform init -upgrade` (or `tofu init -upgrade`) to install the new providers, then commit the updated `.terraform.lock.hcl`.
2. The first `plan` shows in-place updates that only add `terraform_labels` to these resources:
   - the web and worker instance templates
   - the monitoring instance
   - the `zentral` and `dist` buckets

   This is the one-time labels migration of google provider 5.0. These labels are already set on the resources in GCP, so applying the plan only updates the Terraform state. It does not replace instances or start a rolling update of the managed instance groups.
3. Check that the plan contains no other changes. On an older Cloud SQL instance, review any change to a `settings` attribute before you apply.
4. Since provider 6.0, new resources get the `goog-terraform-provisioned = true` label, starting with the next instance template. To turn this off, set `add_terraform_attribution_label = false` in your `provider "google"` block.
5. Since provider 7.0, `google_project_service.disable_on_destroy` defaults to `false`. The example already sets it explicitly.
6. `modules/project`: since provider 6.0, `google_project` cannot be deleted by default (`deletion_policy = "PREVENT"`).

Do not add `ignore_changes` on `labels` to silence these diffs. ztl_admin relies on two labels:

- The Prometheus service discovery on the monitoring instance selects the web and worker instances by `ztl-sa-short-name`.
- The service discovery finds the `zentral` and `dist` buckets by their `usage` label.
