resource "docker_image" "nginx" {
  name         = "nginx:1.28-alpine"
  keep_locally = true
}

resource "docker_container" "proxy" {
  name  = "${var.prefix}-proxy"
  image = docker_image.nginx.image_id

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
