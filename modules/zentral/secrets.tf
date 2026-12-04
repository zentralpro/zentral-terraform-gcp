#
# tls privkey
#

# tls privkey secret
resource "google_secret_manager_secret" "tls_privkey" {
  secret_id = "${local.prefix}-tls-privkey"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# tls privkey read access for web service account
resource "google_secret_manager_secret_iam_member" "tls_privkey" {
  secret_id = google_secret_manager_secret.tls_privkey.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# tls_privkey value or placeholder
resource "google_secret_manager_secret_version" "tls_privkey" {
  secret      = google_secret_manager_secret.tls_privkey.id
  secret_data = var.tls_privkey

  # not managed by tf
  lifecycle {
    ignore_changes = [
      secret_data
    ]
  }
}

#
# db_password: zentral user password for postgres db
#

# db_password secret
resource "google_secret_manager_secret" "db_password" {
  secret_id = "${local.prefix}-db-password"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# db_password read access for web service account
resource "google_secret_manager_secret_iam_member" "db_password_web" {
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# db_password read access for worker service account
resource "google_secret_manager_secret_iam_member" "db_password_worker" {
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# db_password value
resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = random_password.db.result
}

#
# The values Zentral generates for itself: django_secret_key, metrics_bearer_token, the
# ClickHouse passwords (clickhouse.tf), and the ident gateway challenge (ident_gateway.tf).
#
# Terraform creates their secrets with no version, and ztl_admin writes the first one, under a
# lock in the config bucket: the values are not in the state. Each service account can add a
# version to the secrets it reads, and only to those.
#
# Before, Terraform generated the values and wrote them. On a deployment made before, the
# random_password resources and the versions are forgotten, not destroyed (removed blocks): the
# values stay, ztl_admin reads them, and nothing is rotated.
#

locals {
  generated_secret_version_adders = merge(
    {
      for pair in setproduct(["django_secret_key"], ["web", "worker"]) :
      "${pair[0]}-${pair[1]}" => { secret = pair[0], role = pair[1] }
    },
    {
      "metrics_bearer_token-web"        = { secret = "metrics_bearer_token", role = "web" }
      "metrics_bearer_token-monitoring" = { secret = "metrics_bearer_token", role = "monitoring" }
    },
    {
      for key, access in local.clickhouse_password_accesses :
      "clickhouse_${access.user}_password-${access.role}" => { secret = "clickhouse_${access.user}_password", role = access.role }
    },
    local.configure_igw ? { "ident_gateway_challenge-web" = { secret = "ident_gateway_challenge", role = "web" } } : {},
  )

  generated_secret_ids = merge(
    {
      django_secret_key    = google_secret_manager_secret.django_secret_key.secret_id
      metrics_bearer_token = google_secret_manager_secret.metrics_bearer_token.secret_id
    },
    { for user, secret in google_secret_manager_secret.clickhouse_password : "clickhouse_${user}_password" => secret.secret_id },
    { for secret in google_secret_manager_secret.ident_gateway_challenge : "ident_gateway_challenge" => secret.secret_id },
  )
}

# the email of each role: see clickhouse.tf
resource "google_secret_manager_secret_iam_member" "generated_secret_version_adder" {
  for_each  = local.generated_secret_version_adders
  secret_id = local.generated_secret_ids[each.value.secret]
  role      = "roles/secretmanager.secretVersionAdder"
  member    = "serviceAccount:${local.clickhouse_service_account_emails[each.value.role]}"
}

#
# api_secret: zentral API secret for base.json
#
# Zentral has not used it since v2025.10, and ztl_admin newer than 0.1.224 no longer reads it. It
# stays, written by Terraform, for the images with an older ztl_admin, whose configuration still
# has a reference to it.
# TODO: remove in a later release.
#

# generate
resource "random_password" "api_secret" {
  length = 71
}

# api_secret secret
resource "google_secret_manager_secret" "api_secret" {
  secret_id = "${local.prefix}-api-secret"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# api_secret read access for web service account
resource "google_secret_manager_secret_iam_member" "api_secret_web" {
  secret_id = google_secret_manager_secret.api_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# api_secret read access for worker service account
resource "google_secret_manager_secret_iam_member" "api_secret_worker" {
  secret_id = google_secret_manager_secret.api_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# api_secret value
resource "google_secret_manager_secret_version" "api_secret" {
  secret      = google_secret_manager_secret.api_secret.id
  secret_data = random_password.api_secret.result
}

#
# django_secret_key: zentral django app secret key
#

# django_secret_key secret
resource "google_secret_manager_secret" "django_secret_key" {
  secret_id = "${local.prefix}-django-secret-key"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# django_secret_key read access for web service account
resource "google_secret_manager_secret_iam_member" "django_secret_key_web" {
  secret_id = google_secret_manager_secret.django_secret_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# django_secret_key read access for worker service account
resource "google_secret_manager_secret_iam_member" "django_secret_key_worker" {
  secret_id = google_secret_manager_secret.django_secret_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# written by ztl_admin, see above
removed {
  from = random_password.django_secret_key

  lifecycle {
    destroy = false
  }
}

removed {
  from = google_secret_manager_secret_version.django_secret_key

  lifecycle {
    destroy = false
  }
}

#
# metrics_bearer_token: bearer token used to authenticate the prometheus requests
#

# metrics_bearer_token secret
resource "google_secret_manager_secret" "metrics_bearer_token" {
  secret_id = "${local.prefix}-metrics-bearer-token"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# metrics_bearer_token read access for web service account
resource "google_secret_manager_secret_iam_member" "metrics_bearer_token_web" {
  secret_id = google_secret_manager_secret.metrics_bearer_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# metrics_bearer_token read access for monitoring service account
resource "google_secret_manager_secret_iam_member" "metrics_bearer_token_monitoring" {
  secret_id = google_secret_manager_secret.metrics_bearer_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.monitoring.email}"
}

# written by ztl_admin, see above
removed {
  from = random_password.metrics_bearer_token

  lifecycle {
    destroy = false
  }
}

removed {
  from = google_secret_manager_secret_version.metrics_bearer_token

  lifecycle {
    destroy = false
  }
}

#
# geolite2_license_key: api key for the geolite2 DB updates
#

# geolite2_license_key secret
resource "google_secret_manager_secret" "geolite2_license_key" {
  secret_id = "${local.prefix}-geolite2-license-key"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# geolite2_license_key read access for web service accounts
resource "google_secret_manager_secret_iam_member" "geolite2_license_key_web" {
  secret_id = google_secret_manager_secret.geolite2_license_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# geolite2_license_key read access for worker service accounts
resource "google_secret_manager_secret_iam_member" "geolite2_license_key_worker" {
  secret_id = google_secret_manager_secret.geolite2_license_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# geolite2_license_key value
resource "google_secret_manager_secret_version" "geolite2_license_key" {
  secret      = google_secret_manager_secret.geolite2_license_key.id
  secret_data = var.geolite2_license_key
}

#
# splunk_hec_token: Token for Splunk HEC
#

# splunk_hec_token secret
resource "google_secret_manager_secret" "splunk_hec_token" {
  secret_id = "${local.prefix}-splunk-hec-token"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# splunk_hec_token read access for monitoring service account
# used by ztl_admin for example to see if a prometheus target for the worker needs to be added.
resource "google_secret_manager_secret_iam_member" "splunk_hec_token_monitoring" {
  secret_id = google_secret_manager_secret.splunk_hec_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.monitoring.email}"
}

# splunk_hec_token read access for web service accounts
resource "google_secret_manager_secret_iam_member" "splunk_hec_token_web" {
  secret_id = google_secret_manager_secret.splunk_hec_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# splunk_hec_token read access for worker service accounts
resource "google_secret_manager_secret_iam_member" "splunk_hec_token_worker" {
  secret_id = google_secret_manager_secret.splunk_hec_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# splunk_hec_token value
resource "google_secret_manager_secret_version" "splunk_hec_token" {
  secret      = google_secret_manager_secret.splunk_hec_token.id
  secret_data = var.splunk_hec_token
}

#
# splunk_api_token: Authentication token for the Splunk API
#

# splunk_api_token secret
resource "google_secret_manager_secret" "splunk_api_token" {
  secret_id = "${local.prefix}-splunk-api-token"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# splunk_api_token read access for web service accounts
resource "google_secret_manager_secret_iam_member" "splunk_api_token_web" {
  secret_id = google_secret_manager_secret.splunk_api_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# splunk_api_token value
resource "google_secret_manager_secret_version" "splunk_api_token" {
  secret      = google_secret_manager_secret.splunk_api_token.id
  secret_data = var.splunk_api_token
}

#
# splunk_api_cf_access_client_secret: Clouflare secret for the Splunk API
#

# splunk_api_cf_access_client_secret secret
resource "google_secret_manager_secret" "splunk_api_cf_access_client_secret" {
  secret_id = "${local.prefix}-splunk-api-cf-access-client-secret"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# splunk_api_cf_access_client_secret read access for web service accounts
resource "google_secret_manager_secret_iam_member" "splunk_api_cf_access_client_secret_web" {
  secret_id = google_secret_manager_secret.splunk_api_cf_access_client_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# splunk_api_cf_access_client_secret value
resource "google_secret_manager_secret_version" "splunk_api_cf_access_client_secret" {
  secret      = google_secret_manager_secret.splunk_api_cf_access_client_secret.id
  secret_data = var.splunk_api_cf_access_client_secret
}

#
# smtp_relay_password
#

# smtp_relay_password secret
resource "google_secret_manager_secret" "smtp_relay_password" {
  secret_id = "${local.prefix}-smtp-relay-password"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# smtp_relay_password read access for clickhouse service accounts
resource "google_secret_manager_secret_iam_member" "smtp_relay_password_clickhouse" {
  count     = local.clickhouse_count
  secret_id = google_secret_manager_secret.smtp_relay_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.clickhouse[0].email}"
}

# smtp_relay_password read access for monitoring service accounts
resource "google_secret_manager_secret_iam_member" "smtp_relay_password_monitoring" {
  secret_id = google_secret_manager_secret.smtp_relay_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.monitoring.email}"
}

# smtp_relay_password read access for web service accounts
resource "google_secret_manager_secret_iam_member" "smtp_relay_password_web" {
  secret_id = google_secret_manager_secret.smtp_relay_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# smtp_relay_password read access for worker service accounts
resource "google_secret_manager_secret_iam_member" "smtp_relay_password_worker" {
  secret_id = google_secret_manager_secret.smtp_relay_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# smtp_relay_password value
resource "google_secret_manager_secret_version" "smtp_relay_password" {
  secret      = google_secret_manager_secret.smtp_relay_password.id
  secret_data = var.smtp_relay_password
}

#
# crowdstrike_cid
#

# crowdstrike_cid secret
resource "google_secret_manager_secret" "crowdstrike_cid" {
  secret_id = "${local.prefix}-crowdstrike-cid"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# crowdstrike_cid read access for clickhouse service accounts
resource "google_secret_manager_secret_iam_member" "crowdstrike_cid_clickhouse" {
  count     = local.clickhouse_count
  secret_id = google_secret_manager_secret.crowdstrike_cid.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.clickhouse[0].email}"
}

# crowdstrike_cid read access for monitoring service accounts
resource "google_secret_manager_secret_iam_member" "crowdstrike_cid_monitoring" {
  secret_id = google_secret_manager_secret.crowdstrike_cid.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.monitoring.email}"
}

# crowdstrike_cid read access for web service accounts
resource "google_secret_manager_secret_iam_member" "crowdstrike_cid_web" {
  secret_id = google_secret_manager_secret.crowdstrike_cid.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# crowdstrike_cid read access for worker service accounts
resource "google_secret_manager_secret_iam_member" "crowdstrike_cid_worker" {
  secret_id = google_secret_manager_secret.crowdstrike_cid.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# crowdstrike_cid value
resource "google_secret_manager_secret_version" "crowdstrike_cid" {
  secret      = google_secret_manager_secret.crowdstrike_cid.id
  secret_data = var.crowdstrike_cid
}

#
# nessus_key
#

# nessus_key secret
resource "google_secret_manager_secret" "nessus_key" {
  secret_id = "${local.prefix}-nessus-key"
  labels    = local.namespace_only_labels

  replication {
    user_managed {
      replicas {
        location = data.google_client_config.current.region
      }
    }
  }
}

# nessus_key read access for clickhouse service accounts
resource "google_secret_manager_secret_iam_member" "nessus_key_clickhouse" {
  count     = local.clickhouse_count
  secret_id = google_secret_manager_secret.nessus_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.clickhouse[0].email}"
}

# nessus_key read access for monitoring service accounts
resource "google_secret_manager_secret_iam_member" "nessus_key_monitoring" {
  secret_id = google_secret_manager_secret.nessus_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.monitoring.email}"
}

# nessus_key read access for web service accounts
resource "google_secret_manager_secret_iam_member" "nessus_key_web" {
  secret_id = google_secret_manager_secret.nessus_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}

# nessus_key read access for worker service accounts
resource "google_secret_manager_secret_iam_member" "nessus_key_worker" {
  secret_id = google_secret_manager_secret.nessus_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# nessus_key value
resource "google_secret_manager_secret_version" "nessus_key" {
  secret      = google_secret_manager_secret.nessus_key.id
  secret_data = var.nessus_key
}
