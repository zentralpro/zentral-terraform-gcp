#
# Tenant-scoped IAM
#
# The roles of the namespaced deployments, which share their project. Each deployment adds its
# own members (google_project_iam_member, never an authoritative binding), and the roles are
# scoped to the resources of the deployment when the service supports IAM conditions on the
# resource names (Compute Engine instances, Cloud SQL instances), or granted on the resources
# themselves (Pub/Sub topics and subscriptions, secrets, buckets, KMS key rings).
#
# The namespaced deployments get no project-wide Cloud Logging or Cloud Monitoring read access
# (logging.viewer, logging.viewAccessor, monitoring.viewer): those would show the logs and the
# metrics of the whole project, and ztl_admin does not configure the Google Cloud Logging and
# Monitoring Grafana datasources for them. Only a deployment in the default namespace, alone in
# its project, has them.
#

locals {
  # role → service accounts
  tenant_project_roles = {
    "roles/logging.logWriter"       = keys(local.config_bucket_instance_service_accounts)
    "roles/monitoring.metricWriter" = keys(local.config_bucket_instance_service_accounts)
  }

  tenant_project_iam_members = local.namespaced ? merge(
    {
      for pair in flatten([
        for role, service_accounts in local.tenant_project_roles : [
          for sa in service_accounts : { role = role, sa = sa }
        ]
        ]) : "${pair.role}/${pair.sa}" => {
        role   = pair.role
        member = "serviceAccount:${local.config_bucket_instance_service_accounts[pair.sa]}"
      }
    },
    {
      "service-discovery/monitoring" = {
        role   = google_project_iam_custom_role.service-discovery.id
        member = "serviceAccount:${google_service_account.monitoring.email}"
      }
    }
  ) : {}
}

resource "google_project_iam_member" "tenant" {
  for_each = local.tenant_project_iam_members

  project = data.google_client_config.current.project
  role    = each.value.role
  member  = each.value.member
}

#
# Cloud SQL
#
# cloudsql.client on the Cloud SQL instance of the deployment only. The Cloud SQL Auth Proxy
# uses cloudsql.instances.get and cloudsql.instances.connect, checked on the instance.
#

resource "google_project_iam_member" "tenant_cloudsql_client" {
  for_each = local.namespaced ? {
    web    = google_service_account.web.email
    worker = google_service_account.worker.email
  } : {}

  project = data.google_client_config.current.project
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${each.value}"

  condition {
    title       = "${local.prefix}-cloudsql"
    description = "The Cloud SQL instance of the ${var.namespace} deployment"
    expression  = "resource.type == \"sqladmin.googleapis.com/Instance\" && resource.name == \"projects/${data.google_client_config.current.project}/instances/${google_sql_database_instance.zentral.name}\""
  }
}

#
# Worker ports
#
# The monitoring instance reads the Prometheus ports the worker instances publish in a guest
# attribute (see instances.tf), on the worker instances of the deployment only: their names
# start with "<namespace>-worker-", the base instance name of the worker MIG. Only with a config
# bucket: without one, the service discovery role has the permission on all the instances.
#

resource "google_project_iam_custom_role" "worker_guest_attributes" {
  count   = local.config_bucket_enabled ? 1 : 0
  role_id = "${local.custom_role_prefix}WorkerGuestAttributes"
  title   = "${local.display_prefix} worker guest attributes role"
  permissions = [
    "compute.instances.getGuestAttributes",
  ]
}

resource "google_project_iam_member" "worker_guest_attributes" {
  count = local.config_bucket_enabled ? 1 : 0

  project = data.google_client_config.current.project
  role    = google_project_iam_custom_role.worker_guest_attributes[0].id
  member  = "serviceAccount:${google_service_account.monitoring.email}"

  condition {
    title       = "${local.prefix}-worker-instances"
    description = "The worker instances of the ${var.namespace} deployment"
    expression  = "resource.type == \"compute.googleapis.com/Instance\" && resource.name.extract(\"/instances/{name}\").startsWith(\"${google_compute_region_instance_group_manager.worker.base_instance_name}-\")"
  }
}

#
# Pub/Sub
#
# Pub/Sub has no IAM conditions, and a subscription can only be created with a project-wide
# permission, which would also let a deployment create subscriptions on the topics of the
# others. So Terraform creates the subscriptions of the namespaced deployments, named
# <namespace>-<Zentral subscription ID>, and the web and worker service accounts only get
# access to the topics and subscriptions of their deployment. Zentral has to use these names:
# see the subscription_id_prefix of its google_pubsub queues backend.
#

locals {
  pubsub_topics = {
    raw_events      = google_pubsub_topic.raw_events
    events          = google_pubsub_topic.events
    enriched_events = google_pubsub_topic.enriched_events
  }

  # the subscriptions of the Zentral workers: Zentral subscription ID → topic, ack deadline
  pubsub_subscriptions = local.namespaced ? merge(
    {
      "raw-events-subscription"              = { topic = "raw_events", ack_deadline_seconds = 10 }
      "events-subscription"                  = { topic = "events", ack_deadline_seconds = 10 }
      "process-enriched-events-subscription" = { topic = "enriched_events", ack_deadline_seconds = 10 }
    },
    {
      for slug, ack_deadline_seconds in var.pubsub_event_store_subscriptions :
      "${slug}-store-enriched-events-subscription" => { topic = "enriched_events", ack_deadline_seconds = ack_deadline_seconds }
    }
  ) : {}

  pubsub_publishers = local.namespaced ? {
    for pair in setproduct(keys(local.pubsub_topics), ["web", "worker"]) : "${pair[0]}/${pair[1]}" => {
      topic  = pair[0]
      member = "serviceAccount:${pair[1] == "web" ? google_service_account.web.email : google_service_account.worker.email}"
    }
  } : {}
}

resource "google_pubsub_topic_iam_member" "tenant_publisher" {
  for_each = local.pubsub_publishers

  topic  = local.pubsub_topics[each.value.topic].id
  role   = "roles/pubsub.publisher"
  member = each.value.member
}

resource "google_pubsub_subscription" "tenant" {
  for_each = local.pubsub_subscriptions

  name                 = "${local.prefix}-${each.key}"
  topic                = local.pubsub_topics[each.value.topic].id
  labels               = local.namespace_only_labels
  ack_deadline_seconds = each.value.ack_deadline_seconds

  # like the subscriptions Zentral creates, but without the 31-day inactivity expiration
  expiration_policy {
    ttl = ""
  }
}

# consume, and read and update the ack deadline, like Zentral does with its subscriptions
resource "google_project_iam_custom_role" "pubsub_subscriber" {
  count   = local.namespaced ? 1 : 0
  role_id = "${local.custom_role_prefix}PubSubSubscriber"
  title   = "${local.display_prefix} Pub/Sub subscriber role"
  permissions = [
    "pubsub.subscriptions.consume",
    "pubsub.subscriptions.get",
    "pubsub.subscriptions.update",
  ]
}

resource "google_pubsub_subscription_iam_member" "tenant_worker" {
  for_each = local.pubsub_subscriptions

  subscription = google_pubsub_subscription.tenant[each.key].name
  role         = google_project_iam_custom_role.pubsub_subscriber[0].id
  member       = "serviceAccount:${google_service_account.worker.email}"
}
