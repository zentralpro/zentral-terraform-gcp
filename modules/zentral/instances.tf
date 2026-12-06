#
# web instances
#

# provided web image by ID
data "google_compute_image" "web_by_id" {
  count   = var.web_image_id == "LATEST" ? 0 : 1
  filter  = "id = \"${var.web_image_id}\""
  project = var.images_project
}

# provided web image
data "google_compute_image" "web" {
  count   = var.web_image == "LATEST" ? 0 : 1
  name    = var.web_image
  project = var.images_project
}

# latest web image when terraform runs
data "google_compute_image" "web_latest" {
  count   = var.web_image_id == "LATEST" && var.web_image == "LATEST" ? 1 : 0
  family  = "ztl-web${local.image_family_suffix.web}"
  project = var.images_project
}

# instance template for the web instances
resource "google_compute_instance_template" "web" {
  name_prefix = "${local.prefix}-web-instance-template-"
  description = "Zentral template used for the web instances"

  machine_type = var.web_machine_type
  tags         = ["web", "ssh"]
  # the ztl-lb-type label replaces the web instances when the load balancer type changes: ztl_admin
  # configures nginx for it when the instances start.
  labels = merge({
    ztl-sa-short-name = "web"
  }, local.namespace_labels, local.alb ? { ztl-lb-type = "alb" } : {})

  disk {
    source_image = element(concat(
      data.google_compute_image.web_by_id[*].self_link,
      data.google_compute_image.web[*].self_link,
      data.google_compute_image.web_latest[*].self_link,
    ), 0)
    disk_type    = local.disk_type.web
    disk_size_gb = var.web_instance_disk_size
  }

  network_interface {
    subnetwork = var.subnetwork_name
    nic_type   = local.nic_type.web
  }

  service_account {
    email  = google_service_account.web.email
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = <<EOT
#!/bin/bash
systemctl start google-guest-agent
ztl_admin --no-ts${local.ztl_admin_sd_args} --set-sd-module gcp setup
EOT

  lifecycle {
    create_before_destroy = true
  }

}

# autohealing health check for the web instances
# It fails until ztl_admin has set up the instance. During a rolling update, the managed instance
# group deletes an old instance as soon as this check passes on a new one, without looking at the
# load balancer. 3 successes 10s apart take at least 20s: longer than the load balancer health checks
# take to see the new instance as healthy (2 successes 5s apart: the ALB check, and the defaults of
# the legacy check of the network load balancer target pool).
resource "google_compute_health_check" "web_mig" {
  name                = "${local.prefix}-web-mig-autohealing-health-check"
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 3
  unhealthy_threshold = 3

  http_health_check {
    request_path = "/instance-health-check"
    port         = "8081"
  }
}

# managed instance group for the web instances
resource "google_compute_region_instance_group_manager" "web" {
  name = "${local.prefix}-web-mig"

  base_instance_name        = "${local.prefix}-web"
  region                    = data.google_client_config.current.region
  distribution_policy_zones = var.web_mig_distribution_policy_zones

  target_pools = local.alb ? [] : [google_compute_target_pool.web[0].id]
  target_size  = var.web_mig_target_size

  # nginx, for the backend service of the ALB
  dynamic "named_port" {
    for_each = local.alb ? [1] : []
    content {
      name = "http"
      port = 80
    }
  }

  version {
    instance_template = google_compute_instance_template.web.id
  }

  auto_healing_policies {
    health_check      = google_compute_health_check.web_mig.id
    initial_delay_sec = 1200
  }

  update_policy {
    type                         = "PROACTIVE"
    instance_redistribution_type = "PROACTIVE"
    minimal_action               = "REPLACE"
    max_unavailable_fixed        = 0
    max_surge_fixed              = max(3, var.web_mig_target_size)
  }

  lifecycle {
    ignore_changes = [
      version.0.name
    ]
  }
}

#
# worker instances
#

# provided worker image by ID
data "google_compute_image" "worker_by_id" {
  count   = var.worker_image_id == "LATEST" ? 0 : 1
  filter  = "id = \"${var.worker_image_id}\""
  project = var.images_project
}

# provided worker image
data "google_compute_image" "worker" {
  count   = var.worker_image == "LATEST" ? 0 : 1
  name    = var.worker_image
  project = var.images_project
}

# latest worker image when terraform runs
data "google_compute_image" "worker_latest" {
  count   = var.worker_image_id == "LATEST" && var.worker_image == "LATEST" ? 1 : 0
  family  = "ztl-worker${local.image_family_suffix.worker}"
  project = var.images_project
}

# instance template for the worker instances
resource "google_compute_instance_template" "worker" {
  name_prefix = "${local.prefix}-worker-instance-template-"
  description = "Zentral template used for the worker instances"

  machine_type = var.worker_machine_type
  tags         = ["worker", "ssh"]
  labels = merge({
    ztl-sa-short-name = "worker"
  }, local.namespace_labels)

  disk {
    source_image = element(concat(
      data.google_compute_image.worker_by_id[*].self_link,
      data.google_compute_image.worker[*].self_link,
      data.google_compute_image.worker_latest[*].self_link,
    ), 0)
    disk_type    = local.disk_type.worker
    disk_size_gb = var.worker_instance_disk_size
  }

  network_interface {
    subnetwork = var.subnetwork_name
    nic_type   = local.nic_type.worker
  }

  service_account {
    email  = google_service_account.worker.email
    scopes = ["cloud-platform"]
  }

  # ztl_admin publishes the worker Prometheus ports in the zentral/workers guest
  # attribute, for the Prometheus configuration of the monitoring instance
  metadata = {
    enable-guest-attributes = "TRUE"
  }

  metadata_startup_script = <<EOT
#!/bin/bash
systemctl start google-guest-agent
ztl_admin --no-ts${local.ztl_admin_sd_args} --set-sd-module gcp setup
EOT

  lifecycle {
    create_before_destroy = true
  }

}

# autohealing health check for the worker instances
resource "google_compute_health_check" "worker_mig" {
  name                = "${local.prefix}-worker-mig-autohealing-health-check"
  check_interval_sec  = 30
  timeout_sec         = 10
  healthy_threshold   = 1
  unhealthy_threshold = 5

  # the first worker prometheus metrics endpoint is used
  http_health_check {
    request_path = "/metrics"
    port         = "9910"
  }
}

# managed instance group for the worker instances
resource "google_compute_region_instance_group_manager" "worker" {
  name = "${local.prefix}-worker-mig"

  base_instance_name        = "${local.prefix}-worker"
  region                    = data.google_client_config.current.region
  distribution_policy_zones = var.worker_mig_distribution_policy_zones

  target_size = var.worker_mig_target_size

  version {
    instance_template = google_compute_instance_template.worker.id
  }

  auto_healing_policies {
    health_check      = google_compute_health_check.worker_mig.id
    initial_delay_sec = 1200
  }

  update_policy {
    type                         = "PROACTIVE"
    instance_redistribution_type = "PROACTIVE"
    minimal_action               = "REPLACE"
    max_unavailable_fixed        = 0
    max_surge_fixed              = max(3, var.worker_mig_target_size)
  }

  lifecycle {
    ignore_changes = [
      version.0.name
    ]
  }

  # in a namespace, the worker can only read and consume the subscriptions bound to the tag value
  # of the deployment
  depends_on = [
    google_tags_tag_binding.tenant_subscription,
    google_project_iam_member.tenant_pubsub_subscriber,
  ]
}

#
# monitoring instance
#

# provided monitoring image by ID
data "google_compute_image" "monitoring_by_id" {
  count   = var.monitoring_image_id == "LATEST" ? 0 : 1
  filter  = "id = \"${var.monitoring_image_id}\""
  project = var.images_project
}

# provided monitoring image
data "google_compute_image" "monitoring" {
  count   = var.monitoring_image == "LATEST" ? 0 : 1
  name    = var.monitoring_image
  project = var.images_project
}

# latest monitoring image when terraform runs
data "google_compute_image" "monitoring_latest" {
  count   = var.monitoring_image_id == "LATEST" && var.monitoring_image == "LATEST" ? 1 : 0
  family  = "ztl-monitoring${local.image_family_suffix.monitoring}"
  project = var.images_project
}

# monitoring instance prometheus data disk {
resource "google_compute_disk" "prometheus" {
  count  = local.monitoring_instance_count
  name   = "${local.prefix}-monitoring-prometheus-data"
  labels = local.namespace_only_labels
  size   = 20
  type   = local.disk_type.monitoring

  # only used when the disk is created, to migrate the data to a new disk
  snapshot = var.monitoring_prometheus_data_disk_snapshot

  lifecycle {
    ignore_changes = [
      snapshot,
    ]
  }
}

# monitoring instance grafana data disk {
resource "google_compute_disk" "grafana" {
  count  = local.monitoring_instance_count
  name   = "${local.prefix}-monitoring-grafana-data"
  labels = local.namespace_only_labels
  size   = local.use_hyperdisk.monitoring ? local.hyperdisk_min_size : 1
  type   = local.disk_type.monitoring

  # only used when the disk is created, to migrate the data to a new disk
  snapshot = var.monitoring_grafana_data_disk_snapshot

  lifecycle {
    ignore_changes = [
      snapshot,
    ]
  }
}

# monitoring instance reserved internal address
resource "google_compute_address" "monitoring" {
  count        = local.monitoring_instance_count
  name         = "${local.prefix}-monitoring"
  labels       = local.namespace_only_labels
  subnetwork   = var.subnetwork_name
  address_type = "INTERNAL"
  purpose      = "GCE_ENDPOINT"
}

# monitoring instance
resource "google_compute_instance" "monitoring" {
  count                     = local.monitoring_instance_count
  name                      = "${local.prefix}-monitoring"
  machine_type              = var.monitoring_machine_type
  allow_stopping_for_update = true
  tags                      = ["monitoring", "ssh"]
  labels = merge({
    ztl-sa-short-name = "monitoring"
  }, local.namespace_labels)

  boot_disk {
    initialize_params {
      image = element(concat(
        data.google_compute_image.monitoring_by_id[*].self_link,
        data.google_compute_image.monitoring[*].self_link,
        data.google_compute_image.monitoring_latest[*].self_link,
      ), 0)
      size = var.monitoring_instance_disk_size
      type = local.disk_type.monitoring
    }
  }

  attached_disk {
    source      = google_compute_disk.prometheus[0].self_link
    device_name = "prometheus"
  }

  attached_disk {
    source      = google_compute_disk.grafana[0].self_link
    device_name = "grafana"
  }

  network_interface {
    subnetwork = var.subnetwork_name
    network_ip = google_compute_address.monitoring[0].address
    nic_type   = local.nic_type.monitoring
  }

  service_account {
    email  = google_service_account.monitoring.email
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
}

