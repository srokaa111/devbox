output "url" {
  description = "Local entry point shared by all replicas."
  value       = "http://127.0.0.1:${one(docker_container.proxy.ports).external}"
}
