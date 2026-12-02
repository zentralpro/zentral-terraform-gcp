variable "subnet" {
  description = "CIDR block for the region subnet"
  default     = "10.0.1.0/24"
}

variable "manual_nat_ip_address_count" {
  description = "Number of manual IP address to configure for the NAT router"
  default     = 0
}

variable "namespace" {
  description = <<EOT
Namespace of the Zentral deployment: use the namespace of the zentral module.
The default, "ztl", keeps the historical names.
EOT
  type        = string
  default     = "ztl"
  nullable    = false

  validation {
    condition = (
      can(regex("^[a-z][a-z0-9-]{1,9}[a-z0-9]$", var.namespace))
      && !startswith(var.namespace, "goog")
      && !strcontains(var.namespace, "google")
    )
    error_message = "The namespace must be 3 to 11 lowercase letters, digits or dashes, starting with a letter and not ending with a dash, and must not start with \"goog\" or contain \"google\" (bucket names)."
  }
}
