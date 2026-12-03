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
  }
}

# ==========================================================
# 3. Environment group for APP_VERSION
#    Why: provider v1.9.1 sends a maintenance_mode setting on every web
#    service update, which Render rejects for FREE services. Keeping
#    APP_VERSION in an env group lets us change it in place without
#    updating the web service resource itself.
# ==========================================================
resource "render_env_group" "app" {
  name = "${var.service_name}-env"

  env_vars = {
    APP_VERSION = {
      value = var.app_version
    }
  }
}

resource "render_env_group_link" "app" {
  env_group_id = render_env_group.app.id
  service_ids  = [render_web_service.app.id]

  # The provider re-marks the env group id as "known after apply" on every
  # env var change, although an in-place update keeps the same id. Ignoring it
  # here stops a false "update" of the link. (If the env group is ever
  # replaced, re-create the link with: terraform apply -replace=render_env_group_link.app)
  lifecycle {
    ignore_changes = [env_group_id]
  }
}
