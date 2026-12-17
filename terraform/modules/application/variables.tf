variable "prefix" {
  description = "Prefix for Docker resource names."
  type        = string
}

variable "network_name" {
  description = "Name of the existing Docker network."
  type        = string
}

variable "app_dir" {
  description = "Absolute path to the application build context."
  type        = string
}

variable "replicas" {
  description = "Number of application containers."
  type        = number
}

variable "start_port" {
  description = "First loopback port, or null for internal-only replicas."
  type        = number
  default     = null
}

variable "environment" {
  description = "Environment label for the demo response."
  type        = string
  default     = null
}
