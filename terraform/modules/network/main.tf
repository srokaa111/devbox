resource "docker_network" "devbox" {
  name   = var.name
  driver = "bridge"
}
