#
# ClickHouse instance, for the Zentral ClickHouse event store
#
# ztl_admin finds the instance by its "clickhouse" network tag, Prometheus
# by its ztl-sa-short-name label, and ztl_admin mounts the data disk by its
# "clickhouse" device name. The ClickHouse store must be provisioned in
# base.json (apps."zentral.core.stores".provisioning.stores.clickhouse).
#

locals {
  clickhouse_count = var.clickhouse_instance_count > 0 ? 1 : 0

  # ClickHouse users → service accounts allowed to read their password
  clickhouse_password_readers = {
    default = ["clickhouse"]
    grafana = ["clickhouse", "monitoring"]
    zentral = ["clickhouse", "web", "worker"]
  }

  clickhouse_service_account_emails = {
    clickhouse = one(google_service_account.clickhouse[*].email)
    monitoring = google_service_account.monitoring.email
    web        = google_service_account.web.email
    worker     = google_service_account.worker.email
  }

  clickhouse_password_users = var.clickhouse_instance_count > 0 ? toset(keys(local.clickhouse_password_readers)) : toset([])

  clickhouse_password_accesses = var.clickhouse_instance_count > 0 ? {
    for pair in flatten([
      for user, roles in local.clickhouse_password_readers : [
        for role in roles : { user = user, role = role }
      ]
    ]) : "${pair.user}-${pair.role}" => pair
  } : {}
}

#
# Service account
#

resource "google_service_account" "clickhouse" {
  count        = local.clickhouse_count
  account_id   = local.service_account_ids.clickhouse
  display_name = "${local.display_prefix} ClickHouse service account"
  description  = "Service account for the zentral ClickHouse instance"
}

#
# Passwords
#

resource "random_password" "clickhouse" {
  for_each = local.clickhouse_password_users
  length   = 16
}

resource "google_secret_manager_secret" "clickhouse_password" {
  for_each  = local.clickhouse_password_users
  secret_id = "${local.prefix}-clickhouse-${each.key}-password"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# Terraform writes the first version, until ztl_admin can write it on GCP
resource "google_secret_manager_secret_version" "clickhouse_password" {
  for_each    = local.clickhouse_password_users
  secret      = google_secret_manager_secret.clickhouse_password[each.key].id
  secret_data = random_password.clickhouse[each.key].result
}

resource "google_secret_manager_secret_iam_member" "clickhouse_password" {
  for_each  = local.clickhouse_password_accesses
  secret_id = google_secret_manager_secret.clickhouse_password[each.value.user].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${local.clickhouse_service_account_emails[each.value.role]}"
}

#
# Image
#

data "google_compute_image" "clickhouse_by_id" {
  count   = var.clickhouse_instance_count > 0 && var.clickhouse_image_id != "LATEST" ? 1 : 0
  filter  = "id = \"${var.clickhouse_image_id}\""
  project = var.images_project
}

data "google_compute_image" "clickhouse" {
  count   = var.clickhouse_instance_count > 0 && var.clickhouse_image != "LATEST" ? 1 : 0
  name    = var.clickhouse_image
  project = var.images_project
}

data "google_compute_image" "clickhouse_latest" {
  count   = var.clickhouse_instance_count > 0 && var.clickhouse_image_id == "LATEST" && var.clickhouse_image == "LATEST" ? 1 : 0
  family  = "ztl-clickhouse${local.image_family_suffix.clickhouse}"
  project = var.images_project
}

#
# Instance
#

resource "google_compute_disk" "clickhouse" {
  count  = local.clickhouse_count
  name   = "${local.prefix}-clickhouse-data"
  labels = local.namespace_only_labels
  size   = local.use_hyperdisk.clickhouse ? max(var.clickhouse_data_disk_size, local.hyperdisk_min_size) : var.clickhouse_data_disk_size
  type   = local.disk_type.clickhouse
}

# reserved internal address: the web, worker and monitoring instances write it in their configuration
resource "google_compute_address" "clickhouse" {
  count        = local.clickhouse_count
  name         = "${local.prefix}-clickhouse"
  labels       = local.namespace_only_labels
  subnetwork   = var.subnetwork_name
  address_type = "INTERNAL"
  purpose      = "GCE_ENDPOINT"
}

resource "google_compute_instance" "clickhouse" {
  count                     = local.clickhouse_count
  name                      = "${local.prefix}-clickhouse"
  machine_type              = var.clickhouse_machine_type
  allow_stopping_for_update = true
  tags                      = ["clickhouse", "ssh"]
  labels = merge({
    ztl-sa-short-name = "clickhouse"
  }, local.namespace_labels)

  boot_disk {
    initialize_params {
      image = element(concat(
        data.google_compute_image.clickhouse_by_id[*].self_link,
        data.google_compute_image.clickhouse[*].self_link,
        data.google_compute_image.clickhouse_latest[*].self_link,
      ), 0)
      size = var.clickhouse_instance_disk_size
      type = local.disk_type.clickhouse
    }
  }

  attached_disk {
    source      = google_compute_disk.clickhouse[0].self_link
    device_name = "clickhouse"
  }

  network_interface {
    subnetwork = var.subnetwork_name
    network_ip = google_compute_address.clickhouse[0].address
    nic_type   = local.nic_type.clickhouse
  }

  service_account {
    email  = google_service_account.clickhouse[0].email
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = <<EOT
#!/bin/bash
systemctl start google-guest-agent
ztl_admin --no-ts${local.ztl_admin_sd_args} --set-sd-module gcp setup
EOT

  lifecycle {
    ignore_changes = [
      metadata_startup_script,
    ]
  }

  # the passwords must be readable when ztl_admin runs at boot
  depends_on = [
    google_secret_manager_secret_version.clickhouse_password,
    google_secret_manager_secret_iam_member.clickhouse_password,
    google_secret_manager_secret_iam_member.crowdstrike_cid_clickhouse,
    google_secret_manager_secret_iam_member.nessus_key_clickhouse,
    google_secret_manager_secret_iam_member.smtp_relay_password_clickhouse,
  ]
}

#
# Firewall
#

# HTTP interface, for the Zentral ClickHouse store
resource "google_compute_firewall" "allow-clickhouse-http" {
  count       = local.clickhouse_count
  name        = "${local.firewall_prefix}allow-clickhouse-http"
  description = "Allow 8123 (ClickHouse HTTP) from 'web' and 'worker' to 'clickhouse'"
  network     = var.network_id

  allow {
    protocol = "tcp"
    ports    = ["8123"]
  }

  source_tags = ["web", "worker"]
  target_tags = ["clickhouse"]
}

# native interface for the Grafana datasource, and Prometheus metrics
resource "google_compute_firewall" "allow-clickhouse-monitoring" {
  count       = local.clickhouse_count
  name        = "${local.firewall_prefix}allow-clickhouse-monitoring"
  description = "Allow 9000 (ClickHouse native) and 9363 (Prometheus metrics) from 'monitoring' to 'clickhouse'"
  network     = var.network_id

  allow {
    protocol = "tcp"
    ports    = ["9000", "9363"]
  }

  source_tags = ["monitoring"]
  target_tags = ["clickhouse"]
}
