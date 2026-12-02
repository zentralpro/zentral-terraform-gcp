# Changelog

All notable changes to these modules are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versions follow the git tags (`vX.Y.Z`). Changes before `v0.2.46` are only recorded in the git history.

## [Unreleased]

### Added

- `modules/zentral`: support for the Google Axion arm64 machine series N4A and C4A (`n4a-*`, `c4a-*`), in addition to T2A. For these series, the instances use the `ztl-<role>-arm64` image families. For the series that only support Hyperdisk (N4A, C4A, N4, C4, N4D, C4D):
  - the boot and data disks are `hyperdisk-balanced` instead of `pd-ssd`;
  - the Grafana data disk is 4 GB instead of 1 GB, the Hyperdisk minimum;
  - the network interfaces use gVNIC.

  Nothing changes for the other machine series, the default `t2d-standard-1` included.
- `modules/zentral`: the `monitoring_prometheus_data_disk_snapshot` and `monitoring_grafana_data_disk_snapshot` variables. They create the monitoring data disks from snapshots, to keep the data when the disks are replaced. Changing them on an existing disk does nothing.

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

### Moving an existing deployment to arm64 (N4A)

Changing the web and worker machine types replaces the instance templates. The managed instance groups then replace the instances with a rolling update, and the old instances stay in the load balancer until the new ones are ready.

The monitoring instance, its boot disk and its two data disks are replaced, because a `pd-ssd` disk cannot become a Hyperdisk. To keep the Prometheus history and the Grafana data:

1. Stop the monitoring instance, and snapshot its two data disks:

   ```bash
   gcloud compute instances stop ztl-monitoring --zone ZONE
   gcloud compute snapshots create ztl-monitoring-prometheus-data-YYYYMMDD --source-disk ztl-monitoring-prometheus-data --source-disk-zone ZONE
   gcloud compute snapshots create ztl-monitoring-grafana-data-YYYYMMDD --source-disk ztl-monitoring-grafana-data --source-disk-zone ZONE
   ```

2. Set the machine types, and the snapshots, in the `zentral` module:

   ```hcl
   web_machine_type        = "n4a-standard-1"
   worker_machine_type     = "n4a-standard-1"
   monitoring_machine_type = "n4a-standard-1"

   monitoring_prometheus_data_disk_snapshot = "ztl-monitoring-prometheus-data-YYYYMMDD"
   monitoring_grafana_data_disk_snapshot    = "ztl-monitoring-grafana-data-YYYYMMDD"
   ```

   If you pin the images (`*_image` or `*_image_id`), pin `arm64` images.
3. Run `plan`, and check that the new data disks are created from the snapshots, then `apply`.
4. Once the monitoring instance works, you can delete the snapshots. Leave the two variables set: they are ignored once the disks exist.

The disk utilization alert of `modules/monitoring` now covers the root partition of both disk interfaces (`/dev/sda1` and `/dev/nvme0n1p1`). Applying it updates the alert policy in place.
