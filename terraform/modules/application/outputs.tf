output "hostnames" {
  description = "Container names resolved by Docker DNS."
  value       = docker_container.app[*].name
}

output "urls" {
  description = "Local HTTP URL for each application container."
  value = {
    for app in docker_container.app :
    app.name => "http://${one(app.ports).ip}:${one(app.ports).external}"
    if var.start_port != null
  }
}
