#
# Load balancer
#
# Two types, like the AWS alb and nlb modules (lb_type):
#
# - "NLB", the default: a target pool-based external passthrough Network Load Balancer. TCP on all
#   the ports to nginx, which terminates TLS with the certificate of the deployment and verifies
#   the client certificates of the mTLS FQDN.
#
# - "ALB": a regional external Application Load Balancer (Envoy proxies in the proxy-only subnet,
#   proxy_only_subnet_cidr). It terminates TLS with a Certificate Manager certificate, and connects to
#   nginx with HTTP on port 80, like the AWS ALB: ztl_admin configures nginx like behind the AWS
#   ALB when the configuration has lb_type = "ALB". Google encrypts the traffic between the proxies
#   and the instance group backends at the network level. Port 80 redirects to HTTPS. The HTTPS
#   proxy verifies the client certificates of the authenticated origin pulls (origin_pull_ca_pem),
#   instead of nginx. No mTLS FQDN yet: it will need its own trust config and server TLS policy,
#   and a second host.
#
# Both use the same regional static IP address, google_compute_address.zentral, and the same
# forwarding rule resource, google_compute_forwarding_rule.web: switching from one to the other
# replaces the forwarding rule (Terraform deletes the old one, then creates the new one, on the same
# address), so the DNS records do not change. See the CHANGELOG.
#
# This module is the only one that knows the type: it also creates the firewall rules of the
# load balancer, and the proxy-only subnet of the ALB, in the network of the vpc module.
#

locals {
  alb = var.lb_type == "ALB"

  # the name of the network of the vpc module, e.g. "zentral". The firewall rules of the load
  # balancer use it as their network, like when the vpc module created them: moving them to this
  # module changes nothing in them.
  network_name = reverse(split("/", var.network_id))[0]

  # "managed", "self-managed", or null: no certificate
  lb_certificate = var.lb_certificate != null ? var.lb_certificate : (local.alb ? "managed" : null)

  lb_certificate_id = (
    local.lb_certificate == "managed" ? google_certificate_manager_certificate.web_managed[0].id
    : local.lb_certificate == "self-managed" ? google_certificate_manager_certificate.web_self_managed[0].id
    : null
  )

  # nginx realip module. Behind the ALB, the client address is in the X-Forwarded-For header,
  # "[<supplied value>,]<client IP>,<load balancer IP>": nginx trusts the proxy-only subnet, from
  # where the proxies connect, and the address of the load balancer, and takes the last address it
  # does not trust (real_ip_recursive). Like the AWS ALB, where ztl_admin trusts the VPC. The
  # lb_type validations refuse another header behind the ALB: it could come from any client.
  nginx_http_realip = (
    local.alb ? jsonencode({
      set_real_ip_from  = concat(var.set_real_ip_from, compact([var.proxy_only_subnet_cidr, google_compute_address.zentral.address]))
      real_ip_header    = "X-Forwarded-For"
      real_ip_recursive = "on"
    })
    : jsonencode({
      set_real_ip_from = var.set_real_ip_from,
      real_ip_header   = var.real_ip_header == "UNDEFINED" ? null : var.real_ip_header
    })
  )

  # authenticated origin pull CA for nginx: only behind the NLB. Behind the ALB, nginx gets HTTP and
  # the HTTPS proxy verifies the client certificates (see below): ztl_admin gets "UNDEFINED", so
  # that nginx never asks for a client certificate.
  nginx_origin_pull_ca_pem = local.alb ? "UNDEFINED" : var.origin_pull_ca_pem
}

#
# Static IP address, for both types
#

resource "google_compute_address" "zentral" {
  name   = "${local.prefix}-static-ip"
  labels = local.namespace_only_labels
  region = data.google_client_config.current.region
}

#
# NLB
#

# client connections to nginx: the NLB keeps the client addresses. The instances have no public IP
# address: only the NLB brings these connections.
resource "google_compute_firewall" "allow-http-https" {
  count = local.alb ? 0 : 1

  name        = "${local.firewall_prefix}allow-http-https"
  description = "Allow 80 and 443 to 'web' tagged instances"
  network     = local.network_name

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }

  source_ranges = ["0.0.0.0/0"]

  target_tags = ["web"]
}

# legacy health checks of the NLB
# see https://cloud.google.com/load-balancing/docs/health-check-concepts#ip-ranges
resource "google_compute_firewall" "allow-network-lb-health-checks" {
  count = local.alb ? 0 : 1

  name        = "${local.firewall_prefix}allow-network-lb-health-checks"
  description = "Allow the network LB to do health checks on the web instances"
  network     = local.network_name

  allow {
    protocol = "tcp"
    ports    = ["8080"]
  }

  source_ranges = [
    "35.191.0.0/16",
    "209.85.152.0/22",
    "209.85.204.0/22",
  ]

  target_tags = ["web"]
}

# legacy http health check for network load balancer
resource "google_compute_http_health_check" "web" {
  count = local.alb ? 0 : 1

  name         = "${local.prefix}-web-health-check"
  request_path = "/app-health-check"
  port         = 8080
}

resource "google_compute_target_pool" "web" {
  count = local.alb ? 0 : 1

  name   = "${local.prefix}-web-target-pool"
  region = data.google_client_config.current.region

  health_checks = [
    google_compute_http_health_check.web[0].self_link,
  ]
}

# HTTPS for the ALB, all the ports for the NLB
resource "google_compute_forwarding_rule" "web" {
  name                  = "${local.prefix}-web-forwarding-rule"
  labels                = local.namespace_only_labels
  region                = data.google_client_config.current.region
  ip_protocol           = "TCP"
  load_balancing_scheme = local.alb ? "EXTERNAL_MANAGED" : "EXTERNAL"
  port_range            = local.alb ? "443" : "1-65535"
  ip_address            = google_compute_address.zentral.address

  # the ALB forwarding rule needs the network of the proxy-only subnet
  network     = local.alb ? var.network_id : null
  description = local.alb ? "Zentral ALB HTTPS, proxy-only subnet ${var.proxy_only_subnet_cidr}" : null

  target = local.alb ? google_compute_region_target_https_proxy.web[0].id : google_compute_target_pool.web[0].self_link

  # the proxy-only subnet must exist before the ALB forwarding rule, and the ALB only gets traffic
  # once the firewall lets its proxies and health checks in.
  depends_on = [
    google_compute_subnetwork.proxy_only,
    google_compute_firewall.allow-alb-proxies,
    google_compute_firewall.allow-alb-health-checks,
  ]
}

#
# ALB
#

# proxy-only subnet (REGIONAL_MANAGED_PROXY) of the ALB. Its proxies get their addresses there, and
# connect to the web instances from there. One per region and network: the network of the
# deployment. See https://cloud.google.com/load-balancing/docs/proxy-only-subnets
resource "google_compute_subnetwork" "proxy_only" {
  count = local.alb ? 1 : 0

  # <network name>-proxy-only-<region>, e.g. zentral-proxy-only-us-east1
  name = format(
    "%s-proxy-only-%s",
    local.network_name,
    data.google_client_config.current.region,
  )
  ip_cidr_range = var.proxy_only_subnet_cidr
  region        = data.google_client_config.current.region
  purpose       = "REGIONAL_MANAGED_PROXY"
  role          = "ACTIVE"
  network       = var.network_id
}

# the proxies of the ALB connect to nginx on port 80, like the AWS ALB
resource "google_compute_firewall" "allow-alb-proxies" {
  count = local.alb ? 1 : 0

  name        = "${local.firewall_prefix}allow-alb-proxies"
  description = "Allow 80 from the proxy-only subnet of the Application Load Balancer to the 'web' tagged instances"
  network     = local.network_name

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }

  source_ranges = [google_compute_subnetwork.proxy_only[0].ip_cidr_range]

  target_tags = ["web"]
}

# health checks of the ALB on port 80, like the AWS ALB target group health checks
# see https://cloud.google.com/load-balancing/docs/health-check-concepts#ip-ranges
resource "google_compute_firewall" "allow-alb-health-checks" {
  count = local.alb ? 1 : 0

  name        = "${local.firewall_prefix}allow-alb-health-checks"
  description = "Allow the Application Load Balancer to do health checks on the web instances"
  network     = local.network_name

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }

  source_ranges = [
    "35.191.0.0/16",
    "130.211.0.0/22",
  ]

  target_tags = ["web"]
}

# Unlike the AWS target groups (every 35s), the ALB must see a new web instance as healthy quickly:
# the managed instance group deletes the old instances when its own autohealing health check
# passes, and never looks at the ALB. Healthy at most 10s after the app is ready, before the
# autohealing health check (see google_compute_health_check.web_mig).
resource "google_compute_region_health_check" "web_alb" {
  count = local.alb ? 1 : 0

  name                = "${local.prefix}-web-alb-health-check"
  region              = data.google_client_config.current.region
  check_interval_sec  = 5
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 5

  http_health_check {
    port         = 80
    request_path = "/health_check/"
    # the server name of the Zentral nginx virtual host. The default one closes the connections.
    # The AWS ALB target groups cannot set it: they send the IP address of the target, which
    # ztl_admin adds to the server names and to the Django ALLOWED_HOSTS on AWS.
    host = var.fqdn
  }
}

resource "google_compute_region_backend_service" "web" {
  count = local.alb ? 1 : 0

  name                  = "${local.prefix}-web-alb-backend-service"
  region                = data.google_client_config.current.region
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTP"
  port_name             = "http"
  timeout_sec           = var.lb_backend_timeout
  health_checks         = [google_compute_region_health_check.web_alb[0].id]
  security_policy       = var.lb_security_policy

  # like the deregistration delay of the AWS ALB target groups: gunicorn keepalive is 65s
  connection_draining_timeout_sec = 70

  backend {
    group           = google_compute_region_instance_group_manager.web.instance_group
    balancing_mode  = "UTILIZATION"
    capacity_scaler = 1.0
  }

  log_config {
    enable      = var.lb_access_logs_enabled
    sample_rate = var.lb_access_logs_enabled ? 1.0 : null
  }
}

# The paths the AWS ALB answers with a 410, in a single RE2 regex for the URL map: AWS needs 3 rules
# of 5 path patterns. Keep them in sync with the blocked_paths of the AWS alb module.
locals {
  alb_blocked_path_extensions = [
    "aspx",
    "cfm",
    "cgi",
    "env",
    "exe",
    "htaccess",
    "html",
    "jsp",
    "jspa",
    "php",
    "sh",
    "sql",
    "yaml",
    "yml",
  ]
}

# Like the listener rules of the AWS ALB, the URL map answers some requests itself, before nginx:
# - another host than the FQDN: 418, like the default action of the AWS HTTPS listener;
# - /favicon.ico and the blocked paths: 410. The AWS ALB answers 204 for /favicon.ico, but an
#   abort comes with a body, which a 204 must not have.
# A URL map cannot return a fixed response with a body: a fault injection abort, for all the
# requests of a route, returns the status without calling the backend service. /robots.txt needs a
# body: nginx still answers it. nginx keeps the same rules, see the nginx configuration in the
# zentral-images repository.
resource "google_compute_region_url_map" "web" {
  count = local.alb ? 1 : 0

  # the console shows a URL map as a load balancer, under its name.
  # A new name replaces it: create the new one first, the proxy still uses the old one.
  lifecycle {
    create_before_destroy = true
  }

  name            = "${local.prefix}-web-alb"
  region          = data.google_client_config.current.region
  default_service = google_compute_region_backend_service.web[0].id

  # other hosts
  default_route_action {
    fault_injection_policy {
      abort {
        http_status = 418
        percentage  = 100
      }
    }
  }

  # Unlike the classic Application Load Balancer, the port of the Host header is part of the match:
  # without the second entry, "Host: FQDN:443" would get the 418.
  host_rule {
    hosts        = [var.fqdn, "${var.fqdn}:443"]
    path_matcher = "zentral"
  }

  path_matcher {
    name            = "zentral"
    default_service = google_compute_region_backend_service.web[0].id

    # /favicon.ico, or a blocked path
    route_rules {
      priority = 1
      service  = google_compute_region_backend_service.web[0].id

      match_rules {
        full_path_match = "/favicon.ico"
      }

      match_rules {
        regex_match = join("|", [for e in local.alb_blocked_path_extensions : ".*\\.${e}"])
      }

      route_action {
        fault_injection_policy {
          abort {
            http_status = 410
            percentage  = 100
          }
        }
      }
    }
  }
}

# TLS 1.2 minimum, like the ELBSecurityPolicy-TLS13-1-2-2021-06 policy of the AWS ALB
resource "google_compute_region_ssl_policy" "web" {
  count = local.alb ? 1 : 0

  name            = "${local.prefix}-web-alb-ssl-policy"
  region          = data.google_client_config.current.region
  profile         = var.lb_ssl_policy_profile
  min_tls_version = "TLS_1_2"
}

# Authenticated origin pulls (origin_pull_ca_pem), e.g. Cloudflare: behind the NLB, nginx verifies
# the client certificate of the proxy in front of the load balancer. Behind the ALB, nginx only gets
# HTTP: the HTTPS proxy verifies it, with a server TLS policy and the CA in a trust config. Without
# a valid client certificate, the TLS handshake fails (REJECT_INVALID). Only the HTTPS proxy: the
# port 80 redirect and the health checks are not affected. A new origin_pull_ca_pem updates the
# trust config in place.
# See https://cloud.google.com/load-balancing/docs/mtls
locals {
  alb_origin_pull = local.alb && var.origin_pull_ca_pem != "UNDEFINED"

  # one trust anchor per certificate of the PEM bundle, like the nginx ssl_client_certificate file
  alb_origin_pull_ca_pems = regexall(
    "-----BEGIN CERTIFICATE-----[^-]+-----END CERTIFICATE-----",
    var.origin_pull_ca_pem,
  )
}

resource "google_certificate_manager_trust_config" "origin_pull" {
  count = local.alb_origin_pull ? 1 : 0

  name        = "${local.prefix}-web-alb-origin-pull"
  description = "CA of the client certificates of the authenticated origin pulls"
  location    = data.google_client_config.current.region
  labels      = local.namespace_only_labels

  lifecycle {
    precondition {
      condition     = length(local.alb_origin_pull_ca_pems) > 0
      error_message = "Behind the Application Load Balancer, origin_pull_ca_pem must have at least one PEM certificate."
    }
  }

  trust_stores {
    dynamic "trust_anchors" {
      for_each = local.alb_origin_pull_ca_pems
      content {
        pem_certificate = "${trust_anchors.value}\n"
      }
    }
  }
}

resource "google_network_security_server_tls_policy" "origin_pull" {
  count = local.alb_origin_pull ? 1 : 0

  name        = "${local.prefix}-web-alb-origin-pull"
  description = "Authenticated origin pulls: reject the connections without a valid client certificate"
  location    = data.google_client_config.current.region
  labels      = local.namespace_only_labels

  # When origin_pull_ca_pem is removed, the HTTPS proxy must drop the policy before it is deleted,
  # with its trust config: otherwise Terraform deletes them first, and the API refuses
  # (resourceInUseByAnotherResource). Their names are fixed: they are only replaced with the whole
  # deployment (namespace, region).
  lifecycle {
    create_before_destroy = true
  }

  mtls_policy {
    client_validation_mode         = "REJECT_INVALID"
    client_validation_trust_config = google_certificate_manager_trust_config.origin_pull[0].id
  }
}

resource "google_compute_region_target_https_proxy" "web" {
  count = local.alb ? 1 : 0

  name                             = "${local.prefix}-web-alb-https-proxy"
  region                           = data.google_client_config.current.region
  url_map                          = google_compute_region_url_map.web[0].id
  certificate_manager_certificates = [local.lb_certificate_id]
  ssl_policy                       = google_compute_region_ssl_policy.web[0].id
  server_tls_policy                = local.alb_origin_pull ? google_network_security_server_tls_policy.origin_pull[0].id : null
}

# HTTP → HTTPS redirect, like the HTTP listener of the AWS ALB
resource "google_compute_region_url_map" "web_http" {
  count = local.alb ? 1 : 0

  # the console shows a URL map as a load balancer, under its name.
  # A new name replaces it: create the new one first, the proxy still uses the old one.
  lifecycle {
    create_before_destroy = true
  }

  name   = "${local.prefix}-web-alb-http-redirect"
  region = data.google_client_config.current.region

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_region_target_http_proxy" "web" {
  count = local.alb ? 1 : 0

  name    = "${local.prefix}-web-alb-http-proxy"
  region  = data.google_client_config.current.region
  url_map = google_compute_region_url_map.web_http[0].id
}

resource "google_compute_forwarding_rule" "web_http" {
  count = local.alb ? 1 : 0

  name                  = "${local.prefix}-web-alb-http-forwarding-rule"
  labels                = local.namespace_only_labels
  region                = data.google_client_config.current.region
  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  port_range            = "80"
  ip_address            = google_compute_address.zentral.address
  network               = var.network_id
  target                = google_compute_region_target_http_proxy.web[0].id

  # after the replacement of the NLB forwarding rule, which uses all the ports of the address
  depends_on = [google_compute_forwarding_rule.web]
}

#
# Certificate of the ALB
#

# DNS authorization of the Google-managed certificate. Regional certificates need a regional
# PER_PROJECT_RECORD DNS authorization: a CNAME record specific to the project and the FQDN, the
# lb_dns_authorization_record output, to add to the DNS zone of the FQDN.
# See https://cloud.google.com/certificate-manager/docs/deploy-google-managed-regional
resource "google_certificate_manager_dns_authorization" "web" {
  count = local.lb_certificate == "managed" ? 1 : 0

  name     = "${local.prefix}-web-dns-authorization"
  location = data.google_client_config.current.region
  domain   = var.fqdn
  type     = "PER_PROJECT_RECORD"
  labels   = local.namespace_only_labels
}

# Google-managed certificate, issued by Google Trust Services and renewed by Google once the DNS
# authorization record is in place.
resource "google_certificate_manager_certificate" "web_managed" {
  count = local.lb_certificate == "managed" ? 1 : 0

  name     = "${local.prefix}-web-certificate"
  location = data.google_client_config.current.region
  labels   = local.namespace_only_labels

  managed {
    domains            = [var.fqdn]
    dns_authorizations = [google_certificate_manager_dns_authorization.web[0].id]
  }
}

# Self-managed certificate, from tls_cert, tls_chain and tls_privkey. The private key is a
# write-only argument, not stored in the state. A new certificate gets a new name, and replaces the
# previous one on the HTTPS proxy before it is deleted.
resource "google_certificate_manager_certificate" "web_self_managed" {
  count = local.lb_certificate == "self-managed" ? 1 : 0

  name     = "${local.prefix}-web-certificate-${substr(sha256(var.tls_cert), 0, 8)}"
  location = data.google_client_config.current.region
  labels   = local.namespace_only_labels

  self_managed {
    pem_certificate            = "${trimspace(var.tls_cert)}\n${trimspace(var.tls_chain)}\n"
    pem_private_key_wo         = var.tls_privkey
    pem_private_key_wo_version = parseint(substr(sha256(var.tls_cert), 0, 7), 16)
  }

  lifecycle {
    create_before_destroy = true
  }
}
