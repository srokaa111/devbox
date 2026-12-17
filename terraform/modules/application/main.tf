resource "docker_image" "app" {
  name = "${var.prefix}-app:terraform"

  build {
    context = var.app_dir
  }

  # Rebuild when the build inputs change, even if the image tag stays the same.
  triggers = {
    server       = filesha256("${var.app_dir}/server.js")
    dockerfile   = filesha256("${var.app_dir}/Dockerfile")
    dockerignore = filesha256("${var.app_dir}/.dockerignore")
  }
}

resource "docker_container" "app" {
  count = var.replicas

  name     = "${var.prefix}-app-${count.index + 1}"
  hostname = "${var.prefix}-app-${count.index + 1}"
  image    = docker_image.app.image_id
  env      = var.environment == null ? [] : ["DEVBOX_ENV=${var.environment}"]
  restart  = "unless-stopped"
  # Docker's tiny init forwards signals and reaps children. Node runs as a regular process.
  init = true

  healthcheck {
    test     = ["CMD", "node", "-e", "fetch('http://127.0.0.1:3000/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"]
    interval = "5s"
    timeout  = "3s"
    retries  = 3
  }

  networks_advanced {
    name = var.network_name
  }

  dynamic "ports" {
    for_each = var.start_port == null ? [] : [var.start_port]
    content {
      ip       = "127.0.0.1"
      external = ports.value + count.index
      internal = 3000
    }
  }
}
