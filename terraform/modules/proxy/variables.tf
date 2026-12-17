variable "prefix" {
  type = string
}

variable "network_name" {
  type = string
}

variable "host_port" {
  type = number
}

variable "upstreams" {
  description = "Application container names on the same bridge network."
  type        = list(string)

  validation {
    condition     = length(var.upstreams) > 0
    error_message = "Nginx needs at least one replica."
  }
}
