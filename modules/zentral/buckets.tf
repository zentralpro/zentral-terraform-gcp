#
# Zentral
#

# bucket for the zentral app django file storage
resource "google_storage_bucket" "zentral" {
  name = "${local.prefix}-zentral-${data.google_client_config.current.project}"
  labels = merge({
    usage = "zentral"
  }, local.namespace_labels)
  location                    = data.google_client_config.current.region
  storage_class               = "REGIONAL"
  uniform_bucket_level_access = true
  force_destroy               = var.destroy_all_resources
}

# allow the web service account RW access to the zentral bucket
resource "google_storage_bucket_iam_member" "zentral-bucket-web-service-account-access" {
  bucket = google_storage_bucket.zentral.name
  role   = "roles/storage.admin"
  member = "serviceAccount:${google_service_account.web.email}"
}

# allow the worker service account RW access to the zentral bucket
resource "google_storage_bucket_iam_member" "zentral-bucket-worker-service-account-access" {
  bucket = google_storage_bucket.zentral.name
  role   = "roles/storage.admin"
  member = "serviceAccount:${google_service_account.worker.email}"
}

#
# Elasticsearch
#

# bucket for the elasticsearch backups
resource "google_storage_bucket" "elastic" {
  count = var.ek_instance_count > 0 ? 1 : 0
  name  = "${local.prefix}-elastic-${data.google_client_config.current.project}"
  labels = merge({
    usage = "elastic"
  }, local.namespace_labels)
  location                    = data.google_client_config.current.region
  storage_class               = "REGIONAL"
  uniform_bucket_level_access = true
  force_destroy               = var.destroy_all_resources
}

# allow the ek service account RW access to the elactic bucket
resource "google_storage_bucket_iam_member" "elastic-bucket-service-account" {
  count  = var.ek_instance_count > 0 ? 1 : 0
  bucket = google_storage_bucket.elastic[0].name
  role   = "roles/storage.admin"
  member = "serviceAccount:${google_service_account.ek[0].email}"
}

#
# dist
#

# bucket for the distribution of extra software
resource "google_storage_bucket" "dist" {
  name = "${local.prefix}-dist-${data.google_client_config.current.project}"
  labels = merge({
    usage = "dist"
  }, local.namespace_labels)
  location                    = data.google_client_config.current.region
  storage_class               = "REGIONAL"
  uniform_bucket_level_access = true
  force_destroy               = var.destroy_all_resources
}

# allow the ek service account R access to the dist bucket
resource "google_storage_bucket_iam_member" "dist-bucket-ek-service-account" {
  count  = var.ek_instance_count > 0 ? 1 : 0
  bucket = google_storage_bucket.dist.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.ek[0].email}"
}

# allow the monitoring service account R access to the dist bucket
resource "google_storage_bucket_iam_member" "dist-bucket-monitoring-service-account" {
  bucket = google_storage_bucket.dist.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.monitoring.email}"
}

# allow the web service account R access to the dist bucket
resource "google_storage_bucket_iam_member" "dist-bucket-web-service-account-access" {
  bucket = google_storage_bucket.dist.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.web.email}"
}

# allow the worker service account R access to the zentral bucket
resource "google_storage_bucket_iam_member" "dist-bucket-worker-service-account-access" {
  bucket = google_storage_bucket.dist.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.worker.email}"
}

resource "google_storage_bucket_object" "xagt_deb" {
  count  = var.xagt_deb_file != "UNDEFINED" ? 1 : 0
  bucket = google_storage_bucket.dist.name
  name   = basename(var.xagt_deb_file)
  source = var.xagt_deb_file
}

resource "google_storage_bucket_object" "xagt_config" {
  count  = var.xagt_config_file != "UNDEFINED" ? 1 : 0
  bucket = google_storage_bucket.dist.name
  name   = basename(var.xagt_config_file)
  source = var.xagt_config_file
}

resource "google_storage_bucket_object" "nessus_deb" {
  count  = var.nessus_deb_file != "UNDEFINED" ? 1 : 0
  bucket = google_storage_bucket.dist.name
  name   = basename(var.nessus_deb_file)
  source = var.nessus_deb_file
}
