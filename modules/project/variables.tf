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
