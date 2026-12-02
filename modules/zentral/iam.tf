#
# SA for monitoring instance
#

# service account for the monitoring instances
resource "google_service_account" "monitoring" {
  account_id   = local.service_account_ids.monitoring
  display_name = "${local.display_prefix} monitoring service account"
  description  = "Service account for the zentral monitoring instance"
}

#
# SA for web instances with PK
#

# service account for the web instances
resource "google_service_account" "web" {
  account_id   = local.service_account_ids.web
  display_name = "${local.display_prefix} web service account"
  description  = "Service account for the zentral web instances"
}

#
# SA for worker instances with PK
#

# service account for the worker instances
resource "google_service_account" "worker" {
  account_id   = local.service_account_ids.worker
  display_name = "${local.display_prefix} worker service account"
  description  = "Service account for the zentral worker instances"
}

#
# Project-wide roles
#
# A deployment in the default namespace is alone in its project: its project-wide roles are
# authoritative google_project_iam_binding resources, like before. The namespaced deployments
# share their project: each one adds its members with google_project_iam_member resources, and
# only gets the roles it needs, scoped when the service supports it (see tenant_iam.tf).
#

locals {
  project_iam_binding_count = local.namespaced ? 0 : 1
}

#
# Role for service discovery
#
# Without a config bucket, ztl_admin lists the project resources to find the instances, Cloud SQL,
# Redis and the buckets. With a config bucket, Terraform writes them in parameters.json, and only
# the monitoring instance lists the instances, for the Prometheus gce_sd_configs and the worker
# ports. compute.instances.list cannot be scoped: a list is not checked against the instances.
# The worker ports are read with compute.instances.getGuestAttributes, scoped to the worker
# instances of the deployment by name, see tenant_iam.tf.
#

# role with limited permissions for service discovery in the project
resource "google_project_iam_custom_role" "service-discovery" {
  role_id = "${local.custom_role_prefix}ServiceDiscovery"
  title   = "${local.display_prefix} service discovery role"
  permissions = local.config_bucket_enabled ? [
    "compute.instances.list",
    ] : [
    "compute.instances.list",
    "compute.instances.getGuestAttributes", # Prometheus ports of the workers
    "compute.zones.list",
    "storage.buckets.list",
    "cloudsql.instances.list",
    "redis.instances.list"
  ]
}

locals {
  service_discovery_members = local.config_bucket_enabled ? [
    "serviceAccount:${google_service_account.monitoring.email}",
    ] : compact([
      var.clickhouse_instance_count > 0 ? "serviceAccount:${google_service_account.clickhouse[0].email}" : "",
      "serviceAccount:${google_service_account.monitoring.email}",
      "serviceAccount:${google_service_account.web.email}",
      "serviceAccount:${google_service_account.worker.email}"
  ])
}

# bind the role to the instance service accounts
resource "google_project_iam_binding" "project" {
  count   = local.project_iam_binding_count
  project = data.google_client_config.current.project
  role    = google_project_iam_custom_role.service-discovery.id

  members = local.service_discovery_members
}

moved {
  from = google_project_iam_binding.project
  to   = google_project_iam_binding.project[0]
}

# role with signBlob permission for signing GCS blob URLs
resource "google_project_iam_custom_role" "gcs_signing" {
  role_id = "${local.custom_role_prefix}GCSSigning"
  title   = "${local.display_prefix} GCS signing role"
  permissions = [
    "iam.serviceAccounts.signBlob"
  ]
}

# allow the web SA to sign blobs with its own ID
resource "google_service_account_iam_binding" "web_gcs_signing" {
  service_account_id = google_service_account.web.name
  role               = google_project_iam_custom_role.gcs_signing.id
  members = [
    "serviceAccount:${google_service_account.web.email}"
  ]
}

# allow the worker SA to sign blobs with its own ID
resource "google_service_account_iam_binding" "worker_gcs_signing" {
  service_account_id = google_service_account.worker.name
  role               = google_project_iam_custom_role.gcs_signing.id
  members = [
    "serviceAccount:${google_service_account.worker.email}"
  ]
}

# find the logging.logWriter role
data "google_iam_role" "log-writer" {
  name = "roles/logging.logWriter"
}

# assign logging.logWriter role to the service accounts who need it
resource "google_project_iam_binding" "logging" {
  count   = local.project_iam_binding_count
  project = data.google_client_config.current.project
  role    = data.google_iam_role.log-writer.id

  members = compact([
    var.clickhouse_instance_count > 0 ? "serviceAccount:${google_service_account.clickhouse[0].email}" : "",
    "serviceAccount:${google_service_account.monitoring.email}",
    "serviceAccount:${google_service_account.web.email}",
    "serviceAccount:${google_service_account.worker.email}"
  ])
}

# find the monitoring.metricWriter role
data "google_iam_role" "metric-writer" {
  name = "roles/monitoring.metricWriter"
}

# assign monitoring.metricWriter role to the service accounts who need it
resource "google_project_iam_binding" "monitoring" {
  count   = local.project_iam_binding_count
  project = data.google_client_config.current.project
  role    = data.google_iam_role.metric-writer.id

  members = compact([
    var.clickhouse_instance_count > 0 ? "serviceAccount:${google_service_account.clickhouse[0].email}" : "",
    "serviceAccount:${google_service_account.monitoring.email}",
    "serviceAccount:${google_service_account.web.email}",
    "serviceAccount:${google_service_account.worker.email}"
  ])
}

# find the monitoring.viewer role
data "google_iam_role" "monitoring-viewer" {
  name = "roles/monitoring.viewer"
}

# assign monitoring.viewer role to the service accounts who need it
resource "google_project_iam_binding" "monitoring-viewer" {
  count   = local.project_iam_binding_count
  project = data.google_client_config.current.project
  role    = data.google_iam_role.monitoring-viewer.id

  members = [
    "serviceAccount:${google_service_account.monitoring.email}",
  ]
}

# find the logging.viewAccessor role
# for the grafana googlecloud logging datasource
data "google_iam_role" "logging-view-accessor" {
  name = "roles/logging.viewAccessor"
}

# assign monitoring.viewer role to the service accounts who need it
resource "google_project_iam_binding" "logging-view-accessor" {
  count   = local.project_iam_binding_count
  project = data.google_client_config.current.project
  role    = data.google_iam_role.logging-view-accessor.id

  members = [
    "serviceAccount:${google_service_account.monitoring.email}",
  ]
}

# find the logging.viewAccessor role
# for the grafana googlecloud logging datasource
data "google_iam_role" "logging-viewer" {
  name = "roles/logging.viewer"
}

# assign monitoring.viewer role to the service accounts who need it
resource "google_project_iam_binding" "logging-viewer" {
  count   = local.project_iam_binding_count
  project = data.google_client_config.current.project
  role    = data.google_iam_role.logging-viewer.id

  members = [
    "serviceAccount:${google_service_account.monitoring.email}",
  ]
}

# find the cloudsql.client role
data "google_iam_role" "cloudsql-client" {
  name = "roles/cloudsql.client"
}

# assign cloudsql.client role to the service accounts who need it
resource "google_project_iam_binding" "cloudsql-client" {
  count   = local.project_iam_binding_count
  project = data.google_client_config.current.project
  role    = data.google_iam_role.cloudsql-client.id

  members = [
    "serviceAccount:${google_service_account.web.email}",
    "serviceAccount:${google_service_account.worker.email}"
  ]
}

moved {
  from = google_project_iam_binding.cloudsql-client
  to   = google_project_iam_binding.cloudsql-client[0]
}
