variable "name" {
  description = "The project name"
}

variable "project_id" {
  type = string
}

variable "org_id" {
  type = string
}

variable "billing_account" {
  type = string
}

variable "terraform_bucket_location" {
  default = "US"
}

variable "github_infra_repository" {
  description = "Name of the GitHub infrastructure repository for the GitHub actions authentication"
  type        = string
  default     = null
}

variable "github_config_repository" {
  description = "Name of the GitHub configuration repository for the GitHub actions authentication"
  type        = string
  default     = null
}

variable "namespace_tag_key" {
  description = <<EOT
Create the ztl-namespace tag key of the project, for a project shared by namespaced Zentral
deployments ("cell"). Each deployment creates its value, tags its Pub/Sub subscriptions with it,
and its service accounts can only use the subscriptions with its value. Pass the
namespace_tag_key output to the namespace_tag_key variable of the zentral module.
EOT
  type        = bool
  default     = false
  nullable    = false
}
