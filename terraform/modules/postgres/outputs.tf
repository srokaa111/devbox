output "connection" {
  description = "PostgreSQL connection details for containers on the DevBox network."
  value = {
    network = var.network_name
    host    = docker_container.postgres.name
    port    = 5432
    name    = local.db_name
    user    = local.db_user
  }
}
