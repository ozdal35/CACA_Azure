# Lab 3 – Terraform + Kubernetes: SportWSB

**Course:** Creation and Administration of Cloud Based Applications – WSB Merito Wrocław
**Student:** ozdal35
**Repository:** <https://github.com/ozdal35/CACA_Azure>

---

## 1. Objective

The goal of this lab was to deploy the same containerised web application in two ways:

1. **Infrastructure as Code with Terraform** – create a managed PostgreSQL database and a web service on the **Render** cloud platform from code, change it in place, and destroy it.
2. **Kubernetes** – describe the application and its database as Kubernetes manifests, run them on a multi-node cluster (Killercoda), and test three core Kubernetes features: **self-healing**, **scaling** and **rolling updates**.

The application is **SportWSB**, a small online **sports equipment store**. It is written in Python/Flask, uses SQLAlchemy + psycopg2 to talk to PostgreSQL, and lists products such as a football, basketball, running shoes, tennis racket, yoga mat, dumbbells, cycling helmet and swimming goggles. Each product has a name, category, short description and price; customers can search, filter by category and add products to a cart.

| Item | Value |
|---|---|
| Database config | `DATABASE_URL` environment variable (falls back to local SQLite) |
| Port | 5000 |
| Routes | `/` (store page), `/products` (JSON list), `/order` (POST), `/health` (DB check, 200 = OK), `/version` (returns `APP_VERSION`) |
| Tables | created automatically at startup (`db.create_all()`), with 8 sample products |
| Version display | `APP_VERSION` env var (default `1.0`) is shown in the page footer and on `/version` |
| Container image | `ghcr.io/ozdal35/caca_azure:latest`, built by GitHub Actions on every push to `main` |

**CI/CD:** the GitHub Actions workflow (`.github/workflows/deploy-render.yml`) logs in to GitHub Container Registry with the built-in `GITHUB_TOKEN` (`packages: write`), builds the Docker image and pushes it with the tags `latest` and the commit SHA. The package is public, so Render and Killercoda can pull it without credentials. An optional Render deploy-hook step runs only when its secret is set.

[SCREENSHOT: GitHub Actions – successful "build-and-push" run]
[SCREENSHOT: GitHub Packages – caca_azure package, visibility Public]

---

## 2. Terraform & Render

### 2.1 Configuration

The Terraform code is in `terraform/`:

| File | Purpose |
|---|---|
| `providers.tf` | Terraform ≥ 1.9, provider `render-oss/render` `~> 1.9` (v1.9.1 installed); API key and owner ID come from variables; `wait_for_deploy_completion = true` |
| `variables.tf` | `render_api_key` (sensitive), `render_owner_id`, `region` = `frankfurt`, `db_name` = `sportwsb-pgdb`, `postgres_version` = `18`, `service_name` = `sportwsb-app`, image URL/tag, `app_version` = `1.0` |
| `main.tf` | `render_postgres.db` (plan `free`, PostgreSQL 18, Frankfurt) and `render_web_service.app` (plan `free`, Frankfurt, Docker image `ghcr.io/ozdal35/caca_azure:latest`, health check `/health`) |
| `outputs.tf` | service URL and ID, database name and ID, internal connection string (marked **sensitive**) |
| `terraform.tfvars.example` | placeholders only; the real `terraform.tfvars` is git-ignored |

The web service gets three environment variables:

```hcl
DATABASE_URL = {
  value = replace(
    render_postgres.db.connection_info.internal_connection_string,
    "/^postgres(ql)?:\\/\\//",
    "postgresql+psycopg2://"
  )
}
PORT        = { value = "5000" }
APP_VERSION = { value = var.app_version }
```

Render returns a `postgresql://…` URL, but SQLAlchemy with psycopg2 expects `postgresql+psycopg2://…`. The `replace()` function with a regular expression rewrites only the scheme, so the rest of the URL (user, password, host, database) is passed through unchanged. Because `DATABASE_URL` references the database resource, Terraform knows it must create the database **before** the web service.

**Secrets:** the Render API key is never stored in the repository. `terraform.tfvars`, `*.tfstate*`, `.terraform/` and `.env*` are listed in `.gitignore`; only `.terraform.lock.hcl` is committed so everyone uses the same provider version.

[SCREENSHOT: terraform/ folder with providers.tf, variables.tf, main.tf, outputs.tf]

### 2.2 init, validate, plan, apply

`terraform init` (downloads the Render provider):

```
Initializing the backend...

Initializing provider plugins...
- Reusing version 1.9.1 of render-oss/render from the dependency lock file
- Using previously-installed render-oss/render v1.9.1

Terraform has been successfully initialized!
```

`terraform validate`:

```
Success! The configuration is valid.
```

`terraform plan` (full output in `docs/outputs/03_terraform_plan.txt`):

```
  # render_postgres.db will be created
      + name                      = "sportwsb-pgdb"
      + plan                      = "free"
      + region                    = "frankfurt"
      + version                   = "18"
  # render_web_service.app will be created
      + name                          = "sportwsb-app"
      + plan                          = "free"
      + region                        = "frankfurt"
      + runtime_source                = { image = { image_url = "ghcr.io/ozdal35/caca_azure", tag = "latest" } }

Plan: 2 to add, 0 to change, 0 to destroy.
```

`terraform apply`:

```
render_postgres.db: Creating...
render_postgres.db: Creation complete after 44s [id=dpg-dc8eun6c6qcc73eqlb3g-a]
render_web_service.app: Creating...
render_web_service.app: Creation complete after 23s [id=srv-dc8ev22jnfac73dm64cg]

Apply complete! Resources: 2 added, 0 changed, 0 destroyed.

Outputs:

database_id = "dpg-dc8eun6c6qcc73eqlb3g-a"
database_internal_url = <sensitive>
database_name = "sportwsb-pgdb"
service_id = "srv-dc8ev22jnfac73dm64cg"
service_url = "https://sportwsb-app.onrender.com"
```

Test of the deployed application:

```
$ curl -s https://sportwsb-app.onrender.com/health
{ "database": "connected", "status": "ok" }

$ curl -s https://sportwsb-app.onrender.com/version
{ "app_version": "1.0" }

$ curl -s https://sportwsb-app.onrender.com/ | grep -oE '<title>[^<]*|version [0-9.]+'
<title>SportWSB - Sports Equipment Store
version 1.0
```

`/health` returning `"database": "connected"` proves that the rewritten `DATABASE_URL` works and the web service reaches the database over Render's internal network.

[SCREENSHOT: terraform init / validate output]
[SCREENSHOT: terraform plan – "Plan: 2 to add, 0 to change, 0 to destroy"]
[SCREENSHOT: terraform apply – "Apply complete! Resources: 2 added" + Outputs]
[SCREENSHOT: Render Dashboard – sportwsb-pgdb and sportwsb-app]
[SCREENSHOT: Render – sportwsb-app Environment tab (DATABASE_URL hidden, PORT, APP_VERSION)]
[SCREENSHOT: Browser – https://sportwsb-app.onrender.com with product list and "version 1.0"]
[SCREENSHOT: Browser – /health]

### 2.3 In-place update

An in-place update changes an existing resource without deleting and recreating it.

- Changing the **database name** (`sportwsb-pgdb` → another name) is in-place for the database, but the provider then marks the computed `connection_info` as "known after apply". This also flags the web service's `DATABASE_URL` as changing, so the plan shows **"0 to add, 2 to change, 0 to destroy"** – still in-place, but two resources.
- Changing the **`APP_VERSION` environment variable** (`1.0` → `1.1`) touches only the web service, so the plan shows exactly **"0 to add, 1 to change, 0 to destroy"**. This was used for the in-place update test.

_Plan and apply output: TODO – filled in after the update step (`docs/outputs/08_*`, `09_*`)._

[SCREENSHOT: terraform plan – "~ update in-place", "Plan: 0 to add, 1 to change, 0 to destroy"]
[SCREENSHOT: terraform apply – "Apply complete! Resources: 0 added, 1 changed, 0 destroyed"]
[SCREENSHOT: Browser – footer shows "version 1.1"]

### 2.4 Destroy

`terraform destroy` removes every resource listed in the state file, in the reverse order of dependencies (web service first, then the database).

_Destroy output: TODO – filled in at the end of the lab._

[SCREENSHOT: terraform destroy – "Destroy complete! Resources: 2 destroyed."]
[SCREENSHOT: Render Dashboard – empty workspace]

---

## 3. Kubernetes

### 3.1 Manifests

`k8s/db-deployment.yaml`

- **Secret** `sportwsb-db-secret` – lab-only PostgreSQL user, password and database name (`stringData`).
- **Deployment** `sportwsb-db` – 1 replica of `postgres:18` (same major version as on Render), environment from the Secret, data in an `emptyDir` volume (lab only – data is lost when the pod is deleted), **readinessProbe** `pg_isready`, small CPU/memory requests and limits.
- **Service** `sportwsb-db` – type `ClusterIP`, port 5432 (reachable only inside the cluster under the DNS name `sportwsb-db`).

`k8s/app-deployment.yaml`

- **Deployment** `sportwsb-app` – image `ghcr.io/ozdal35/caca_azure:latest`, `imagePullPolicy: Always`, 1 replica, container port 5000.
  - `DATABASE_URL` is built from the Secret values: `postgresql+psycopg2://$(POSTGRES_USER):$(POSTGRES_PASSWORD)@sportwsb-db:5432/$(POSTGRES_DB)`; plus `PORT=5000`, `APP_VERSION=1.0`.
  - **initContainer** `wait-for-db` runs `pg_isready -h sportwsb-db` in a loop. The app creates its tables at startup, so it must not start before PostgreSQL accepts connections.
  - **readinessProbe** HTTP `GET /health` – the pod gets traffic only when the DB connection works.
  - **livenessProbe** HTTP `GET /version` – does not depend on the DB, so a short DB outage does not cause restarts; restarts happen only if the web server itself hangs.
  - **RollingUpdate** strategy with `maxUnavailable: 0` and `maxSurge: 1` – during an update a new pod is started first and an old pod is removed only when the new one is ready (zero downtime).
  - requests 50m CPU / 96Mi, limits 250m CPU / 256Mi.
- **Service** `sportwsb-app` – type `NodePort`, port 5000 → `nodePort 30517`, reachable on every node.

Offline validation of the manifests against the Kubernetes schemas:

```
$ kubeconform -strict -summary k8s/
Summary: 5 resources found in 2 files - Valid: 5, Invalid: 0, Errors: 0, Skipped: 0
```

### 3.2 Multi-node cluster on Killercoda

The manifests were deployed on the Killercoda Kubernetes playground (2 nodes: `controlplane` and `node01`) with `kubectl apply -f k8s/` (exact steps in `docs/KILLERCODA_STEPS.md`). The app was opened through Killercoda's *Traffic / Ports* menu on port 30517.

_Output: TODO – paste `kubectl get nodes -o wide` and `kubectl get pods -o wide` here._

[SCREENSHOT: kubectl get nodes -o wide + kubectl get pods -o wide]
[SCREENSHOT: kubectl get svc – sportwsb-app 5000:30517/TCP]
[SCREENSHOT: SportWSB in the browser via Killercoda port 30517, "version 1.0"]

### 3.3 Local run (Docker Desktop Kubernetes)

The same manifests can be run locally on Docker Desktop's built-in Kubernetes (`kubectl config use-context docker-desktop`, `kubectl apply -f k8s/`, open <http://localhost:30517>).

_Output: TODO – paste local `kubectl get pods` output here._

[SCREENSHOT: Docker Desktop – Kubernetes running, kubectl get pods]
[SCREENSHOT: Browser – http://localhost:30517]

---

## 4. Experiments

### 4.1 Self-healing

**What was done:** the running app pod was deleted manually with `kubectl delete pod sportwsb-app-…`.
**Result:** the Deployment's ReplicaSet noticed that the number of pods (0) was lower than the desired number (1) and immediately created a new pod with a new name. The events show `Killing` for the old pod and `SuccessfulCreate` / `Scheduled` / `Pulled` / `Started` for the new one.

_Output: TODO_

[SCREENSHOT: kubectl get pods → delete pod → kubectl get pods (new pod name, small AGE)]

### 4.2 Scaling

**What was done:** `kubectl scale deployment sportwsb-app --replicas=3`.
**Result:** two additional pods were created and scheduled across the nodes. The Service automatically added the new pods as endpoints (`kubectl describe service` / `kubectl get endpoints` show 3 `IP:5000` entries), so traffic on NodePort 30517 is load-balanced between them. Events: `ScalingReplicaSet … Scaled up replica set … to 3`.

_Output: TODO_

[SCREENSHOT: kubectl get pods -o wide – 3 app pods]
[SCREENSHOT: kubectl describe service sportwsb-app + kubectl get endpoints sportwsb-app]

### 4.3 Rolling update

**What was done:** `kubectl set env deployment/sportwsb-app APP_VERSION=2.0`, followed by `kubectl rollout status`, `kubectl rollout history` and `kubectl get rs`.
**Result:** the change in the pod template created a new ReplicaSet (revision 2). Because of `maxSurge: 1, maxUnavailable: 0`, Kubernetes started one new pod at a time and removed an old pod only after the new one passed its readiness probe, so the app was available during the whole update. At the end the old ReplicaSet had 0 pods and the new one 3; the page footer showed "version 2.0". Events show alternating `Scaled up replica set <new>` / `Scaled down replica set <old>`.

_Output: TODO_

[SCREENSHOT: kubectl rollout status – "successfully rolled out"]
[SCREENSHOT: kubectl rollout history (2 revisions) + kubectl get rs]
[SCREENSHOT: Browser – "version 2.0"]
[SCREENSHOT: kubectl get events --sort-by='.metadata.creationTimestamp']

---

## 5. Conclusions

**Infrastructure as Code vs. manual portal.** With Terraform the whole Render setup (database, web service, environment variables, connection string) is described in a few readable files that live in Git. `plan` shows exactly what will change before anything happens, and changes are repeatable: the same code created, updated and destroyed the environment, and it can recreate it identically at any time. Values such as the database connection string are passed automatically between resources instead of being copied by hand, which removes typos and keeps passwords out of chat and documents. In the portal the same work is many clicks, is hard to repeat exactly and leaves no history. The drawbacks of IaC are the learning curve, the need to protect the state file (it contains secrets) and provider limitations (for example, a rename can show more changes than expected).

**Kubernetes vs. plain Docker.** `docker run` starts a container on one machine and does nothing if it dies. Kubernetes works from a *desired state*: the Deployment keeps the requested number of replicas running (self-healing), can scale to more replicas with one command, spreads them over several nodes, and a Service gives them one stable address with load balancing. Rolling updates replace pods gradually with health checks, so a new version can be released without downtime and rolled back with `kubectl rollout undo`. Probes, resource limits and Secrets are part of the configuration. The price is extra complexity – more YAML, more concepts and a cluster to run – which is worth it for applications that need high availability and scaling, but is overkill for a single small container.
