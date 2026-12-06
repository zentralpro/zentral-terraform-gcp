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
# Like the AWS SQS queues: Terraform creates the subscriptions of the core workers, and Zentral
# creates the subscriptions of its event stores. Pub/Sub has no IAM conditions on the resource
# names, but it has them on the tags. The subscriptions of a namespaced deployment are named
# <namespace>-<Zentral subscription ID> and tagged with its value of the ztl-namespace tag key of
# the project (see the project module):
#
# - web and worker publish to the topics of the deployment;
# - worker can create subscriptions in the project (pubsub.subscriptions.create cannot be
#   scoped: the subscription does not exist yet), but only attach them to the enriched events
#   topic of the deployment, and only tag them with the value of the deployment;
# - worker can only consume, read and update the subscriptions tagged with the value of the
#   deployment.
#
# Pub/Sub does not check the tag value given when a subscription is created: a deployment can
# create a subscription with the value of another one, on its own topic. That only gives its own
# events away. Zentral checks the topic of an existing subscription, so that another deployment
# cannot make it read a subscription that it created first with the same name.
#
# A subscription deleted with its tag binding leaves the binding behind, inline tag or explicit
# binding alike: Pub/Sub removes it hours or days later, and until then the tag value cannot be
# deleted. Nobody can list or delete the binding of a deleted subscription. The core subscriptions
# are tagged with a google_tags_tag_binding, which Terraform deletes first, then the subscription
# and the tag value.
#
# The store subscriptions are not in the Terraform state, and Zentral creates them with inline tags:
# before destroying the deployment, delete the bindings of its subscriptions to its tag value, then
# its store subscriptions (see the README). A store subscription that Pub/Sub expired with its
# binding still blocks the tag value: namespace_tag_value_deletion_policy = "ABANDON" leaves it to
# be deleted after the destroy.
#

locals {
  pubsub_topics = {
    raw_events      = google_pubsub_topic.raw_events
    events          = google_pubsub_topic.events
    enriched_events = google_pubsub_topic.enriched_events
  }

  # the subscriptions of the core Zentral workers: Zentral subscription ID → topic
  pubsub_subscriptions = local.namespaced ? {
    "raw-events-subscription"              = "raw_events"
    "events-subscription"                  = "events"
    "process-enriched-events-subscription" = "enriched_events"
  } : {}

  pubsub_publishers = local.namespaced ? {
    for pair in setproduct(keys(local.pubsub_topics), ["web", "worker"]) : "${pair[0]}/${pair[1]}" => {
      topic  = pair[0]
      member = "serviceAccount:${pair[1] == "web" ? google_service_account.web.email : google_service_account.worker.email}"
    }
  } : {}

  # the tags of the subscriptions Zentral creates
  pubsub_subscription_tags = local.namespaced ? {
    (var.namespace_tag_key) = google_tags_tag_value.namespace[0].id
  } : null
}

resource "google_tags_tag_value" "namespace" {
  count           = local.namespaced ? 1 : 0
  parent          = var.namespace_tag_key
  short_name      = var.namespace
  description     = "Zentral ${var.namespace} deployment"
  deletion_policy = var.namespace_tag_value_deletion_policy
}

resource "google_pubsub_topic_iam_member" "tenant_publisher" {
  for_each = local.pubsub_publishers

  topic  = local.pubsub_topics[each.value.topic].id
  role   = "roles/pubsub.publisher"
  member = each.value.member
}

resource "google_pubsub_subscription" "tenant" {
  for_each = local.pubsub_subscriptions

  name   = "${local.prefix}-${each.key}"
  topic  = local.pubsub_topics[each.value].id
  labels = local.namespace_only_labels

  # like the subscriptions Zentral creates, but without the 31-day inactivity expiration
  expiration_policy {
    ttl = ""
  }
}

data "google_project" "current" {
  count      = local.namespaced ? 1 : 0
  project_id = data.google_client_config.current.project
}

# the tag of the subscriptions, deleted before them
resource "google_tags_tag_binding" "tenant_subscription" {
  for_each = google_pubsub_subscription.tenant

  parent    = "//pubsub.googleapis.com/projects/${data.google_project.current[0].number}/subscriptions/${each.value.name}"
  tag_value = google_tags_tag_value.namespace[0].id

  # a replaced subscription keeps its name, and so the parent of its binding: replace the binding
  # too, deleted before the old subscription, created on the new one
  lifecycle {
    replace_triggered_by = [google_pubsub_subscription.tenant[each.key]]
  }
}

# create the subscriptions of the event stores…
resource "google_project_iam_custom_role" "pubsub_subscription_creator" {
  count   = local.namespaced ? 1 : 0
  role_id = "${local.custom_role_prefix}PubSubSubscriptionCreator"
  title   = "${local.display_prefix} Pub/Sub subscription creator role"
  permissions = [
    "pubsub.subscriptions.create",
    "pubsub.subscriptions.createTagBinding",
  ]
}

resource "google_project_iam_member" "tenant_pubsub_subscription_creator" {
  count   = local.namespaced ? 1 : 0
  project = data.google_client_config.current.project
  role    = google_project_iam_custom_role.pubsub_subscription_creator[0].id
  member  = "serviceAccount:${google_service_account.worker.email}"
}

# …on the enriched events topic of the deployment only (pubsub.topics.attachSubscription)
resource "google_pubsub_topic_iam_member" "tenant_worker_attach_subscription" {
  count  = local.namespaced ? 1 : 0
  topic  = google_pubsub_topic.enriched_events.id
  role   = "roles/pubsub.subscriber"
  member = "serviceAccount:${google_service_account.worker.email}"
}

# …tagged with the value of the deployment. Creating a resource with a tag needs
# resourcemanager.tagValueBindings.create on the tag value too: without it, Pub/Sub refuses the
# subscription with a 403, and the event store gets no events.
resource "google_tags_tag_value_iam_member" "tenant_worker_tag_user" {
  count     = local.namespaced ? 1 : 0
  tag_value = google_tags_tag_value.namespace[0].name
  role      = "roles/resourcemanager.tagUser"
  member    = "serviceAccount:${google_service_account.worker.email}"
}

# consume, and read and update the ack deadline, like Zentral does with its subscriptions, on the
# subscriptions with the tag value of the deployment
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

resource "google_project_iam_member" "tenant_pubsub_subscriber" {
  count   = local.namespaced ? 1 : 0
  project = data.google_client_config.current.project
  role    = google_project_iam_custom_role.pubsub_subscriber[0].id
  member  = "serviceAccount:${google_service_account.worker.email}"

  condition {
    title       = "${local.prefix}-subscriptions"
    description = "The Pub/Sub subscriptions of the ${var.namespace} deployment"
    expression  = "resource.matchTagId(\"${var.namespace_tag_key}\", \"${google_tags_tag_value.namespace[0].id}\")"
  }
}
