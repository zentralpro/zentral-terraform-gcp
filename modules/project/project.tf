# the project

resource "google_project" "this" {
  name                = var.name
  project_id          = var.project_id
  org_id              = var.org_id
  billing_account     = var.billing_account
  auto_create_network = false

  lifecycle {
    ignore_changes = [
      org_id,
      folder_id,
      billing_account,
      auto_create_network
    ]
  }
}

resource "google_project_service" "service_usage" {
  project            = google_project.this.project_id
  service            = "serviceusage.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "iam_credentials" {
  project            = google_project.this.project_id
  service            = "iamcredentials.googleapis.com"
  disable_on_destroy = false
}

# certificate of the Application Load Balancer (lb_type = "ALB" in the zentral module). Enabled
# here, with the roles/certificatemanager.owner role of the terraform-infra service account, so that
# the deployment does not have to change its own google_project_service resources.
resource "google_project_service" "certificate_manager" {
  project            = google_project.this.project_id
  service            = "certificatemanager.googleapis.com"
  disable_on_destroy = false
}

# server TLS policy of the Application Load Balancer, for the authenticated origin pulls
# (origin_pull_ca_pem in the zentral module), with the roles/networksecurity.editor role of the
# terraform-infra service account. Same reason as above.
resource "google_project_service" "network_security" {
  project            = google_project.this.project_id
  service            = "networksecurity.googleapis.com"
  disable_on_destroy = false
}
