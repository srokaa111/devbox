resource "docker_image" "postgres" {
  name         = "postgres:16-alpine"
  keep_locally = true
}

resource "docker_volume" "postgres" {
  name = "${var.prefix}-postgres-data"
}

locals {
  db_name = "devbox"
  db_user = "devbox"
}

resource "docker_container" "postgres" {
  name  = "${var.prefix}-db"
  image = docker_image.postgres.image_id

  # PostgreSQL uses these settings only when initializing an empty volume.
  env = [
    "POSTGRES_DB=${local.db_name}",
    "POSTGRES_USER=${local.db_user}",
    "POSTGRES_PASSWORD=${var.db_password}",
  ]

  networks_advanced {
    name = var.network_name
  }

  volumes {
    volume_name    = docker_volume.postgres.name
    container_path = "/var/lib/postgresql/data"
  }
}
