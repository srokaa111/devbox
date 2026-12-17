resource "docker_image" "nginx" {
  name         = "nginx:1.28-alpine"
  keep_locally = true
}

resource "docker_container" "proxy" {
  name    = "${var.prefix}-proxy"
  image   = docker_image.nginx.image_id
  restart = "unless-stopped"

  # Exercise the route through Nginx to an application replica.
  healthcheck {
    test     = ["CMD", "wget", "-q", "-O", "/dev/null", "http://127.0.0.1/health"]
    interval = "5s"
    timeout  = "3s"
    retries  = 3
  }

  networks_advanced {
    name = var.network_name
  }

  ports {
    ip       = "127.0.0.1"
    external = var.host_port
    internal = 80
  }

  upload {
    file    = "/etc/nginx/conf.d/default.conf"
    content = templatefile("${path.module}/nginx.conf.tftpl", { upstreams = var.upstreams })
  }
}
