# allow IAP to connect to the ssh tagged instances
resource "google_compute_firewall" "allow-iap-ssh" {
  name        = "${local.firewall_prefix}allow-iap-ssh"
  description = "Allow SSH to 'ssh' tagged instances through IAP"
  network     = google_compute_network.zentral.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["35.235.240.0/20"]

  target_tags = ["ssh"]
}

# The firewall rules of the load balancer, NLB or ALB, are in the zentral module (lb_type).

# allow autohealing health checks to the web tagged instances
# see https://cloud.google.com/load-balancing/docs/health-check-concepts#ip-ranges
resource "google_compute_firewall" "allow-web-mig-health-checks" {
  name        = "${local.firewall_prefix}allow-web-mig-health-checks"
  description = "Allow the web managed instance group to do health checks"
  network     = google_compute_network.zentral.name

  allow {
    protocol = "tcp"
    ports    = ["8081"]
  }

  source_ranges = [
    "35.191.0.0/16",
    "130.211.0.0/22"
  ]

  target_tags = ["web"]
}

# allow autohealing health checks to the worker tagged instances
# the first worker prometheus metrics endpoint is used
# see https://cloud.google.com/load-balancing/docs/health-check-concepts#ip-ranges
resource "google_compute_firewall" "allow-worker-mig-health-checks" {
  name        = "${local.firewall_prefix}allow-worker-mig-health-checks"
  description = "Allow the worker managed instance group to do health checks"
  network     = google_compute_network.zentral.name

  allow {
    protocol = "tcp"
    ports    = ["9910"]
  }

  source_ranges = [
    "35.191.0.0/16",
    "130.211.0.0/22"
  ]

  target_tags = ["worker"]
}

# allow prometheus scraping
resource "google_compute_firewall" "allow-prometheus-scraping" {
  name        = "${local.firewall_prefix}allow-prometheus-scraping"
  description = "Allow 9900-9950 from 'monitoring' to targets"
  network     = google_compute_network.zentral.name

  allow {
    protocol = "tcp"
    ports    = ["9900-9950"]
  }

  source_tags = ["monitoring"]
  target_tags = ["web", "worker"]
}

# allow proxying for monitoring
resource "google_compute_firewall" "allow-monitoring-proxying" {
  name        = "${local.firewall_prefix}allow-monitoring-proxying"
  description = "Allow 8001 (Grafana) and 9090 (Prometheus) from 'web' to 'monitoring'"

  network = google_compute_network.zentral.name

  allow {
    protocol = "tcp"
    ports    = ["8001", "9090"]
  }

  source_tags = ["web"]
  target_tags = ["monitoring"]
}

# allow Grafana access from worker for configuration
resource "google_compute_firewall" "allow-worker-grafana" {
  name        = "${local.firewall_prefix}allow-worker-grafana"
  description = "Allow 8001 (Grafana) from 'worker' to 'monitoring'"

  network = google_compute_network.zentral.name

  allow {
    protocol = "tcp"
    ports    = ["8001"]
  }

  source_tags = ["worker"]
  target_tags = ["monitoring"]
}
