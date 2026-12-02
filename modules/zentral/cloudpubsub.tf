# A deployment in the default namespace, alone in its project, lets Zentral create its
# subscriptions. The namespaced deployments get access to their own topics and subscriptions only,
# see tenant_iam.tf.
resource "google_project_iam_member" "web_cloud_pubsub" {
  count   = local.namespaced ? 0 : 1
  project = data.google_client_config.current.project
  role    = "roles/pubsub.editor"
  member  = "serviceAccount:${google_service_account.web.email}"
}

resource "google_project_iam_member" "worker_cloud_pubsub" {
  count   = local.namespaced ? 0 : 1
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

moved {
  from = google_project_iam_member.web_cloud_pubsub
  to   = google_project_iam_member.web_cloud_pubsub[0]
}

moved {
  from = google_project_iam_member.worker_cloud_pubsub
  to   = google_project_iam_member.worker_cloud_pubsub[0]
}
