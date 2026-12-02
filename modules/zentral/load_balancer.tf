# legacy http health check for network load balancer
resource "google_compute_http_health_check" "web" {
  name         = "${local.prefix}-web-health-check"
  request_path = "/app-health-check"
  port         = 8080
}

resource "google_compute_target_pool" "web" {
  name   = "${local.prefix}-web-target-pool"
  region = data.google_client_config.current.region

  health_checks = [
    google_compute_http_health_check.web.self_link,
  ]
}

resource "google_compute_address" "zentral" {
  name   = "${local.prefix}-static-ip"
  labels = local.namespace_only_labels
  region = data.google_client_config.current.region
}

resource "google_compute_forwarding_rule" "web" {
  name                  = "${local.prefix}-web-forwarding-rule"
  labels                = local.namespace_only_labels
  region                = data.google_client_config.current.region
  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL"
  port_range            = "1-65535"
  ip_address            = google_compute_address.zentral.address

  target = google_compute_target_pool.web.self_link
}
