variable "prefix" {
  description = "Prefix for Docker resource names."
  type        = string
}

variable "network_name" {
  description = "Name of the existing Docker network."
  type        = string
}

variable "db_password" {
  description = "Password used when initializing PostgreSQL."
  type        = string
  sensitive   = true
}
