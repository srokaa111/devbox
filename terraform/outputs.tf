output "app_count" {
  description = "Number of application containers managed by DevBox."
  value       = length(module.application.hostnames)
}

output "app_urls" {
  description = "Named environments expose one proxy URL. Standalone exposes each replica."
  value       = local.use_proxy ? { proxy = module.proxy[0].url } : module.application.urls
}

output "database" {
  description = "PostgreSQL connection details for containers on the DevBox network."
  value       = module.postgres.connection
}
