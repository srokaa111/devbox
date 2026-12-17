# Preserve the original root resources, including every indexed app replica.
moved {
  from = docker_network.devbox
  to   = module.network.docker_network.devbox
}

moved {
  from = docker_image.app
  to   = module.application.docker_image.app
}

moved {
  from = docker_container.app
  to   = module.application.docker_container.app
}

moved {
  from = docker_image.postgres
  to   = module.postgres.docker_image.postgres
}

moved {
  from = docker_volume.postgres
  to   = module.postgres.docker_volume.postgres
}

moved {
  from = docker_container.postgres
  to   = module.postgres.docker_container.postgres
}
