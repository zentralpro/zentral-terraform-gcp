resource "google_project_iam_member" "web_cloud_pubsub" {
  project = data.google_client_config.current.project
  role    = "roles/pubsub.editor"
  member  = "serviceAccount:${google_service_account.web.email}"
}

resource "google_project_iam_member" "worker_cloud_pubsub" {
  project = data.google_client_config.current.project
  role    = "roles/pubsub.editor"
  member  = "serviceAccount:${google_service_account.worker.email}"
}

resource "google_pubsub_topic" "raw_events" {
  name   = "${local.prefix}-raw-events-topic"
  labels = local.namespace_only_labels

  message_storage_policy {
    allowed_persistence_regions = [
      data.google_client_config.current.region,
    ]
  }
}

resource "google_pubsub_topic" "events" {
  name   = "${local.prefix}-events-topic"
  labels = local.namespace_only_labels

  message_storage_policy {
    allowed_persistence_regions = [
      data.google_client_config.current.region,
    ]
  }
}

resource "google_pubsub_topic" "enriched_events" {
  name   = "${local.prefix}-enriched-events-topic"
  labels = local.namespace_only_labels

  message_storage_policy {
    allowed_persistence_regions = [
      data.google_client_config.current.region,
    ]
  }
}
