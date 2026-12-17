output "name" {
  description = "Bridge network name for container attachments."
  value       = docker_network.devbox.name
}
