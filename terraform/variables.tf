variable "db_password" {
  description = "Initial password for the local PostgreSQL devbox user."
  type        = string
  sensitive   = true
  nullable    = false

  validation {
    condition     = length(trimspace(var.db_password)) > 0
    error_message = "Set a non-empty db_password in terraform.tfvars."
  }
}

variable "app_count" {
  description = "Number of DevBox application containers to run."
  type        = number
  default     = 2
  nullable    = false

  validation {
    condition     = var.app_count >= 1 && floor(var.app_count) == var.app_count
    error_message = "app_count must be a positive whole number."
  }
}

variable "app_start_port" {
  description = "Proxy port for named environments, or first published port for standalone."
  type        = number
  default     = 3001
  nullable    = false

  validation {
    condition     = var.app_start_port >= 1 && floor(var.app_start_port) == var.app_start_port && var.app_start_port + (terraform.workspace == "default" ? var.app_count - 1 : 0) <= 65535
    error_message = "app_start_port must be a positive whole number and the last port must not exceed 65535."
  }
}
