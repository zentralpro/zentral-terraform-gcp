# The ztl-namespace tag key, for a project shared by namespaced Zentral deployments. IAM conditions
# cannot use the names of the Pub/Sub subscriptions, but they can use their tags: each deployment
# creates its value, and its service accounts can only use the subscriptions tagged with it.

resource "google_tags_tag_key" "namespace" {
  count       = var.namespace_tag_key ? 1 : 0
  parent      = "projects/${google_project.this.project_id}"
  short_name  = "ztl-namespace"
  description = "Namespace of the Zentral deployment of a resource"
}

# the deployments create their tag values and tag their subscriptions
resource "google_project_iam_member" "terraform_infra_tags" {
  for_each = var.namespace_tag_key ? toset([
    "roles/resourcemanager.tagAdmin",
    "roles/resourcemanager.tagUser",
  ]) : toset([])
  project = google_project.this.project_id
  role    = each.key
  member  = "serviceAccount:${google_service_account.terraform_infra.email}"
}
