# ==========================================================
# 1. Managed PostgreSQL database (free plan)
#    Note: Render allows only ONE free Postgres per workspace.
# ==========================================================
resource "render_postgres" "db" {
  name    = var.db_name
  plan    = "free"
  version = var.postgres_version
  region  = var.region
}

# ==========================================================
# 2. Web service running our Docker image from GHCR
# ==========================================================
resource "render_web_service" "app" {
  name   = var.service_name
  plan   = "free"
  region = var.region

  runtime_source = {
    image = {
      image_url = var.image_url # public GHCR image -> no registry credential needed
      tag       = var.image_tag
    }
  }

  # Render calls this path to check that the app (and its DB connection) is healthy
  health_check_path = "/health"

  env_vars = {
    # Render gives "postgresql://..." (or "postgres://..."); SQLAlchemy + psycopg2
    # wants "postgresql+psycopg2://...", so we rewrite only the scheme with a regex.
    DATABASE_URL = {
      value = replace(
        render_postgres.db.connection_info.internal_connection_string,
        "/^postgres(ql)?:\\/\\//",
        "postgresql+psycopg2://"
      )
    }

    PORT = {
      value = "5000"
    }

    APP_VERSION = {
      value = var.app_version
    }
  }
}
