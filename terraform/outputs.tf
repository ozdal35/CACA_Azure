output "service_id" {
  description = "Render web service ID"
  value       = render_web_service.app.id
}

output "service_url" {
  description = "Public URL of the application"
  value       = render_web_service.app.url
}

output "database_id" {
  description = "Render PostgreSQL ID"
  value       = render_postgres.db.id
}

output "database_name" {
  description = "Render PostgreSQL instance name"
  value       = render_postgres.db.name
}

output "database_internal_url" {
  description = "Internal PostgreSQL connection string (secret!)"
  value       = render_postgres.db.connection_info.internal_connection_string
  sensitive   = true
}

output "env_group_id" {
  description = "Render environment group holding APP_VERSION"
  value       = render_env_group.app.id
}
