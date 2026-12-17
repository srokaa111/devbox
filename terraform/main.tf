provider "docker" {}

locals {
  # Keep the original deployment's Docker names and state intact.
  prefix    = terraform.workspace == "default" ? "devbox" : "devbox-${terraform.workspace}"
  use_proxy = terraform.workspace != "default"
}

module "network" {
  source = "./modules/network"
  name   = "${local.prefix}-network"
}

module "application" {
  source       = "./modules/application"
  prefix       = local.prefix
  network_name = module.network.name
  app_dir      = abspath("${path.module}/../app")
  replicas     = var.app_count
  start_port   = local.use_proxy ? null : var.app_start_port
  environment  = local.use_proxy ? terraform.workspace : null
}

module "proxy" {
  count        = local.use_proxy ? 1 : 0
  source       = "./modules/proxy"
  prefix       = local.prefix
  network_name = module.network.name
  host_port    = var.app_start_port
  upstreams    = module.application.hostnames
}

module "postgres" {
  source       = "./modules/postgres"
  prefix       = local.prefix
  network_name = module.network.name
  db_password  = var.db_password
}
