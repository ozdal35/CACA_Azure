# ---------- Render credentials ----------
variable "render_api_key" {
  description = "Render API key (Account Settings -> API Keys)"
  type        = string
  sensitive   = true
}

variable "render_owner_id" {
  description = "Render owner/workspace ID (usr-... or tea-...)"
  type        = string
}

# ---------- General ----------
variable "region" {
  description = "Render region for all resources"
  type        = string
  default     = "frankfurt"
}

# ---------- Database ----------
variable "db_name" {
  description = "Name of the Render PostgreSQL instance (changed later for the in-place update test)"
  type        = string
  default     = "wsbpizza-pgdb2"
}

variable "postgres_version" {
  description = "PostgreSQL major version"
  type        = string
  default     = "18"
}

# ---------- Web service ----------
variable "service_name" {
  description = "Name of the Render web service"
  type        = string
  default     = "pizzawsb-app2"
}

variable "image_url" {
  description = "Docker image (without tag) built by GitHub Actions and pushed to GHCR"
  type        = string
  default     = "ghcr.io/ozdal35/caca_azure"
}

variable "image_tag" {
  description = "Docker image tag"
  type        = string
  default     = "latest"
}

variable "app_version" {
  description = "Value of the APP_VERSION env var shown in the app footer and on /version"
  type        = string
  default     = "1.0"
}
