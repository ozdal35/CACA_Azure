# Lab 3 – Terraform + Kubernetes: SportWSB

**Course:** Creation and Administration of Cloud Based Applications – WSB Merito Wrocław
**Student:** ozdal35
**Repository:** <https://github.com/ozdal35/CACA_Azure>

---

## 1. Objective

The goal of this lab was to deploy the same containerised web application in two ways:

1. **Infrastructure as Code with Terraform** – create a managed PostgreSQL database and a web service on the **Render** cloud platform from code, change it in place, and destroy it.
2. **Kubernetes** – describe the application and its database as Kubernetes manifests, run them on a multi-node cluster (Killercoda), and test three core Kubernetes features: **self-healing**, **scaling** and **rolling updates**.

The application is **SportWSB**, a small online **sports equipment store**. It is written in Python/Flask, uses SQLAlchemy + psycopg2 to talk to PostgreSQL, and lists products such as a football, basketball, running shoes, tennis racket, yoga mat, dumbbells, cycling helmet and swimming goggles. Each product has a name, category, short description and price; customers can search, filter by category, add products to a cart, remove single items from the cart ("Remove") or empty it ("Clear cart"). The cart lives in the browser (JavaScript), the order is sent to `/order`.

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
| `main.tf` | `render_postgres.db` (plan `free`, PostgreSQL 18, Frankfurt), `render_web_service.app` (plan `free`, Frankfurt, Docker image `ghcr.io/ozdal35/caca_azure:latest`, health check `/health`), `render_env_group.app` (holds `APP_VERSION`) and `render_env_group_link.app` (links the group to the service) |
| `outputs.tf` | service URL and ID, database name and ID, env group ID, internal connection string (marked **sensitive**) |
| `terraform.tfvars.example` | placeholders only; the real `terraform.tfvars` is git-ignored |

The web service gets `DATABASE_URL` and `PORT` directly, and `APP_VERSION` through a linked environment group (reason in section 2.3):

```hcl
# render_web_service.app
env_vars = {
  DATABASE_URL = {
    value = replace(
      render_postgres.db.connection_info.internal_connection_string,
      "/^postgres(ql)?:\\/\\//",
      "postgresql+psycopg2://"
    )
  }
  PORT = { value = "5000" }
}

resource "render_env_group" "app" {
  name     = "${var.service_name}-env"
  env_vars = { APP_VERSION = { value = var.app_version } }
}

resource "render_env_group_link" "app" {
  env_group_id = render_env_group.app.id
  service_ids  = [render_web_service.app.id]
  lifecycle { ignore_changes = [env_group_id] }
}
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

An in-place update changes an existing resource without deleting and recreating it. The test was: change `APP_VERSION` from `1.0` to `1.1` (the version is visible in the page footer and on `/version`).

**Problem found.** The first attempt (with `APP_VERSION` set directly on the web service) gave the expected plan "0 to add, 1 to change, 0 to destroy", but the apply failed:

```
render_web_service.app: Modifying... [id=srv-dc8ev22jnfac73dm64cg]

Error: Error updating service

Could not update service, unexpected error: could not update service:
maintenance mode can only be configured for non-free tier services
```

Reading the provider source code (render-oss/render v1.9.1, the same in v1.6–v1.8) showed the cause: the `maintenance_mode` attribute has a default value (`enabled = false`), so the provider sends it on **every** update of a web service, and Render's API rejects that field for free services (checked directly with the Render API: a PATCH with `maintenanceMode` → HTTP 400, without it → HTTP 200). So with this provider a free web service cannot be updated in place at all. Nothing was changed by the failed apply.

Other notes:
- Changing the **database name** is in-place for the database, but it marks the computed `connection_info` as "known after apply", which also flags the web service's `DATABASE_URL` → "0 to add, 2 to change" (and would hit the same web-service error).

**Solution.** `APP_VERSION` was moved into a **Render environment group** (`render_env_group`) linked to the service (`render_env_group_link`). Updating an env group uses a different API endpoint, so the web service resource is not touched. Introducing this required one-time replacement of the free web service (`terraform apply -replace=render_web_service.app` → "3 to add, 0 to change, 1 to destroy"; the database and the URL stayed the same). The provider also re-marks the env group `id` as "known after apply" on each change, which would show a false update of the link, so the link has `lifecycle { ignore_changes = [env_group_id] }` (an in-place update keeps the same id).

Plan for the update (`docs/outputs/13_terraform_plan_update_app_version.txt`):

```
  # render_env_group.app will be updated in-place
  ~ resource "render_env_group" "app" {
      ~ env_vars = {
          ~ "APP_VERSION" = {
              ~ value          = (sensitive value)

Plan: 0 to add, 1 to change, 0 to destroy.
```

Apply:

```
render_env_group.app: Modifying... [id=evg-dc8f7g7avr4c73bijf2g]
render_env_group.app: Modifications complete after 0s [id=evg-dc8f7g7avr4c73bijf2g]

Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
```

The env group id is the same before and after, which shows the resource was updated, not recreated.

**Redeploy and image version.** Render applies changed environment variables only on the next deploy, and an env group change made through the API does not start one. A deploy was therefore triggered with the Render API (`POST /v1/services/{id}/deploys`, `docs/outputs/15_render_redeploy_api.txt`). Each deploy of an image-based service resolves the tag again, so the deploy also pulled the newest `latest` image (with the new cart "Remove" feature). Render shows the linux/amd64 digest `sha256:deed48df…`, which is exactly the amd64 image inside the current `ghcr.io/ozdal35/caca_azure:latest` index – the Terraform state stores only the tag (`latest`), no digest, so nothing was pinned to the old image. (Adding the service's Render deploy hook as the `RENDER_DEPLOY_HOOK_URL` GitHub secret would make every push redeploy automatically.)

Live check after the update (`docs/outputs/16_render_live_checks_v1.1.txt`):

```
$ curl -s https://sportwsb-app.onrender.com/version
{ "app_version": "1.1" }

Playwright browser test on the live site:
footer: SportWSB · version 1.1
after adding Football + Yoga Mat: ["Football 129.00 PLN Remove","Yoga Mat 89.00 PLN Remove"] | total 218.00 PLN
after removing Football:          ["Yoga Mat 89.00 PLN Remove"] | total 89.00 PLN
after Clear cart:                 ["Cart is empty"] | total 0.00 PLN
RESULT: remove PASS, clear PASS, footer version 1.1 PASS
```

A final `terraform plan` reports "No changes. Your infrastructure matches the configuration."

[SCREENSHOT: terraform plan – "~ update in-place" render_env_group.app, "Plan: 0 to add, 1 to change, 0 to destroy"]
[SCREENSHOT: terraform apply – "Apply complete! Resources: 0 added, 1 changed, 0 destroyed"]
[SCREENSHOT: Render – Environment Groups – sportwsb-app-env with APP_VERSION = 1.1]
[SCREENSHOT: Render – sportwsb-app Events/Deploys – latest deploy "live", image digest]
[SCREENSHOT: Browser – footer shows "version 1.1" and /version]
[SCREENSHOT: Browser – cart with items and Remove buttons, then after removing one]

### 2.4 Destroy

`terraform destroy` removes every resource listed in the state file, in the reverse order of dependencies (env group link first, then the web service and env group, and finally the database).

First a destroy plan was created and reviewed (`terraform plan -destroy -out=tfplan-destroy`), then applied (`docs/outputs/18_*`, `19_*`):

```
  # render_env_group.app will be destroyed
  # render_env_group_link.app will be destroyed
  # render_postgres.db will be destroyed
  # render_web_service.app will be destroyed
Plan: 0 to add, 0 to change, 4 to destroy.

render_env_group_link.app: Destroying...
render_env_group_link.app: Destruction complete after 0s
render_env_group.app: Destroying... [id=evg-dc8f7g7avr4c73bijf2g]
render_web_service.app: Destroying... [id=srv-dc8f7gfavr4c73bijg50]
render_env_group.app: Destruction complete after 0s
render_web_service.app: Destruction complete after 1s
render_postgres.db: Destroying... [id=dpg-dc8eun6c6qcc73eqlb3g-a]
render_postgres.db: Destruction complete after 0s

Apply complete! Resources: 0 added, 0 changed, 4 destroyed.
```

The order follows the dependencies in reverse: the link first, the database last (the web service depended on it). Afterwards `terraform state list` is empty, the Render API returns `[]` for services, PostgreSQL instances and env groups, and the old URL returns HTTP 404 (`docs/outputs/20_after_destroy_checks.txt`).

[SCREENSHOT: terraform destroy – "Plan: 0 to add, 0 to change, 4 to destroy" and "Resources: 0 added, 0 changed, 4 destroyed."]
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

The manifests were deployed on the Killercoda Kubernetes playground with `kubectl apply -f k8s/` (exact steps in `docs/KILLERCODA_STEPS.md`, full session in `docs/outputs/21_killercoda_session.txt`). The app was opened through Killercoda's *Traffic / Ports* menu on port 30517.

```
$ kubectl apply -f k8s/
deployment.apps/sportwsb-app created
service/sportwsb-app created
secret/sportwsb-db-secret created
deployment.apps/sportwsb-db created
service/sportwsb-db created

$ kubectl get nodes -o wide
NAME           STATUS   ROLES           AGE   VERSION   INTERNAL-IP   ...   CONTAINER-RUNTIME
controlplane   Ready    control-plane   27d   v1.37.1   172.30.1.2    ...   containerd://2.2.1
node01         Ready    <none>          27d   v1.37.1   172.30.2.2    ...   containerd://2.2.1

$ kubectl get pods -o wide        # ~20 s after apply
NAME                            READY   STATUS              RESTARTS   AGE   IP       NODE
sportwsb-app-6dff7c5875-rvwt8   0/1     Init:0/1            0          19s   <none>   node01
sportwsb-db-685998df46-drxxw    0/1     ContainerCreating   0          19s   <none>   node01

$ kubectl get pods -o wide        # ~1 min after apply
NAME                            READY   STATUS    RESTARTS   AGE   IP             NODE
sportwsb-app-6dff7c5875-rvwt8   1/1     Running   0          64s   192.168.1.8    node01
sportwsb-db-685998df46-drxxw    1/1     Running   0          64s   192.168.1.38   node01
```

The cluster has two nodes (`controlplane` and worker `node01`, Kubernetes v1.37.1). At first the app pod is in `Init:0/1`: its `wait-for-db` init container waits until PostgreSQL accepts connections. Only then does the app start, create its tables and become `1/1 Running` (readiness probe `/health` = 200). Both images were pulled from public registries without credentials (`postgres:18` from Docker Hub, `ghcr.io/ozdal35/caca_azure:latest` from GHCR – see the `Pulled` events).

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

**What was done:** the running **database** pod was deleted manually, to simulate a crash.

```
$ kubectl get pods
NAME                            READY   STATUS    RESTARTS   AGE
sportwsb-app-6dff7c5875-rvwt8   1/1     Running   0          3m5s
sportwsb-db-685998df46-drxxw    1/1     Running   0          3m5s

$ kubectl delete pod sportwsb-db-685998df46-drxxw
pod "sportwsb-db-685998df46-drxxw" deleted from default namespace

$ kubectl get pods
NAME                            READY   STATUS    RESTARTS   AGE
sportwsb-app-6dff7c5875-rvwt8   1/1     Running   0          4m56s
sportwsb-db-685998df46-7txz8    1/1     Running   0          14s
```

Events:

```
2m16s  Normal   Killing           pod/sportwsb-db-685998df46-drxxw     Stopping container postgres
2m16s  Normal   SuccessfulCreate  replicaset/sportwsb-db-685998df46    Created pod: sportwsb-db-685998df46-7txz8
2m16s  Normal   Scheduled         pod/sportwsb-db-685998df46-7txz8     Successfully assigned default/sportwsb-db-685998df46-7txz8 to node01
2m16s  Normal   Pulled            pod/sportwsb-db-685998df46-7txz8     Container image "postgres:18" already present on machine
2m16s  Normal   Started           pod/sportwsb-db-685998df46-7txz8     Container started
2m14s  Warning  Unhealthy         pod/sportwsb-app-6dff7c5875-rvwt8    Readiness probe failed: HTTP probe failed with statuscode: 500
```

**Result:** the ReplicaSet `sportwsb-db-685998df46` saw 0 running pods instead of the desired 1 and immediately created a replacement (`…-7txz8`, AGE 14 s) – in the same second as the old pod was stopped. The Service `sportwsb-db` kept the same name and ClusterIP, so the app reconnected automatically. During the few seconds without a database the app's **readiness probe** (`/health`) returned 500, so Kubernetes temporarily took the app pod out of the Service instead of sending users to a broken pod; the liveness probe (`/version`) did not restart it, and the app pod kept running (RESTARTS 0).

Note: the database uses an `emptyDir` volume, so the new database pod started **empty** – data does not survive a pod deletion. The app creates its tables and sample products only at startup, so the product list was restored when the app pods were recreated during the rolling update (4.3). In production the database would use a PersistentVolumeClaim (or a managed database such as Render PostgreSQL in part 2).

[SCREENSHOT: kubectl get pods → delete pod → kubectl get pods (new pod name, small AGE)]

### 4.2 Scaling

**What was done:** the app was scaled from 1 to 3 replicas.

```
$ kubectl scale deployment sportwsb-app --replicas=3
deployment.apps/sportwsb-app scaled

$ kubectl get pods -o wide
NAME                            READY   STATUS     RESTARTS   AGE     IP              NODE
sportwsb-app-6dff7c5875-mhmtn   0/1     Init:0/1   0          10s     <none>          controlplane
sportwsb-app-6dff7c5875-rplpv   1/1     Running    0          10s     192.168.1.57    node01
sportwsb-app-6dff7c5875-rvwt8   1/1     Running    0          5m54s   192.168.1.8     node01
sportwsb-db-685998df46-7txz8    1/1     Running    0          72s     192.168.1.200   node01

$ kubectl describe service sportwsb-app
Selector:                 app=sportwsb-app
Type:                     NodePort
IP:                       10.97.132.113
Port:                     <unset>  5000/TCP
TargetPort:               5000/TCP
NodePort:                 <unset>  30517/TCP
Endpoints:                192.168.1.8:5000,192.168.1.57:5000
```

Events:

```
74s  Normal  ScalingReplicaSet  deployment/sportwsb-app             Scaled up replica set sportwsb-app-6dff7c5875 from 1 to 3
74s  Normal  SuccessfulCreate   replicaset/sportwsb-app-6dff7c5875  Created pod: sportwsb-app-6dff7c5875-rplpv
74s  Normal  SuccessfulCreate   replicaset/sportwsb-app-6dff7c5875  Created pod: sportwsb-app-6dff7c5875-mhmtn
74s  Normal  Scheduled          pod/sportwsb-app-6dff7c5875-mhmtn   Successfully assigned default/sportwsb-app-6dff7c5875-mhmtn to controlplane
74s  Normal  Scheduled          pod/sportwsb-app-6dff7c5875-rplpv   Successfully assigned default/sportwsb-app-6dff7c5875-rplpv to node01
```

**Result:** the ReplicaSet created two new pods and the scheduler spread them over **both nodes** (`node01` and `controlplane`). The new pod on `controlplane` first had to download the images (that node had not run them before), so at the moment of `describe service` it was still in `Init:0/1`. The Service's `Endpoints` therefore listed only the **2 ready pods** – a pod is added to the load balancer only after its readiness probe succeeds, so users never reach a pod that is still starting. A few seconds later the third pod was Running (event `Started` at 45 s) and became the third endpoint. Traffic on NodePort 30517 is load-balanced across all ready pods.

[SCREENSHOT: kubectl get pods -o wide – 3 app pods on 2 nodes]
[SCREENSHOT: kubectl describe service sportwsb-app (NodePort 30517, Endpoints)]

### 4.3 Rolling update

**What was done:** the app version was changed while 3 replicas were running.

```
$ kubectl set env deployment/sportwsb-app APP_VERSION=2.0
deployment.apps/sportwsb-app env updated

$ kubectl rollout status deployment/sportwsb-app
Waiting for deployment "sportwsb-app" rollout to finish: 2 out of 3 new replicas have been updated...
Waiting for deployment "sportwsb-app" rollout to finish: 1 old replicas are pending termination...
deployment "sportwsb-app" successfully rolled out

$ kubectl get pods
NAME                            READY   STATUS    RESTARTS   AGE
sportwsb-app-66dfdd8958-7r7f9   1/1     Running   0          20s
sportwsb-app-66dfdd8958-b7p7l   1/1     Running   0          11s
sportwsb-app-66dfdd8958-jqchn   1/1     Running   0          28s
sportwsb-db-685998df46-7txz8    1/1     Running   0          2m4s
```

Events (old ReplicaSet `6dff7c5875` = version 1.0, new ReplicaSet `66dfdd8958` = version 2.0):

```
40s  ScalingReplicaSet  Scaled up replica set sportwsb-app-66dfdd8958 from 0 to 1
32s  ScalingReplicaSet  Scaled up replica set sportwsb-app-66dfdd8958 from 1 to 2
32s  ScalingReplicaSet  Scaled down replica set sportwsb-app-6dff7c5875 from 3 to 2
32s  Killing            pod/sportwsb-app-6dff7c5875-rplpv  Stopping container sportwsb-app
24s  ScalingReplicaSet  Scaled down replica set sportwsb-app-6dff7c5875 from 2 to 1
23s  ScalingReplicaSet  Scaled up replica set sportwsb-app-66dfdd8958 from 2 to 3
16s  ScalingReplicaSet  Scaled down replica set sportwsb-app-6dff7c5875 from 1 to 0
16s  Killing            pod/sportwsb-app-6dff7c5875-rvwt8  Stopping container sportwsb-app
```

**Result:** changing an environment variable changes the pod template, so the Deployment created a new ReplicaSet (`66dfdd8958`, revision 2) and moved the pods to it step by step. The events show exactly the configured strategy `maxSurge: 1, maxUnavailable: 0`: first one **extra** new pod was started (3 old + 1 new), and an old pod was stopped only **after** a new pod was ready; this repeated until the old ReplicaSet was scaled down to 0. There were never fewer than 3 ready pods, so the application stayed available during the whole update (zero downtime). The whole rollout took about 25 seconds. All new pod names start with `sportwsb-app-66dfdd8958-`, and the page footer shows "version 2.0".

_`kubectl rollout history` / `kubectl get rs` / `kubectl get endpoints`: TODO – paste if run._

[SCREENSHOT: kubectl rollout status – "successfully rolled out"]
[SCREENSHOT: kubectl rollout history (2 revisions) + kubectl get rs]
[SCREENSHOT: Browser – "version 2.0"]
[SCREENSHOT: kubectl get events --sort-by='.metadata.creationTimestamp']

---

## 5. Conclusions

**Infrastructure as Code vs. manual portal.** With Terraform the whole Render setup (database, web service, environment variables, connection string) is described in a few readable files that live in Git. `plan` shows exactly what will change before anything happens, and changes are repeatable: the same code created, updated and destroyed the environment, and it can recreate it identically at any time. Values such as the database connection string are passed automatically between resources instead of being copied by hand, which removes typos and keeps passwords out of chat and documents. In the portal the same work is many clicks, is hard to repeat exactly and leaves no history. The drawbacks of IaC are the learning curve, the need to protect the state file (it contains secrets) and provider limitations: in this lab the Render provider could not update a free web service at all (it always sends a paid-only `maintenance_mode` field), and a rename showed more changes than expected. Such problems are visible in `plan`/`apply` output and can be solved in code (here: an environment group), but they require reading documentation and sometimes the provider source.

**Kubernetes vs. plain Docker.** `docker run` starts a container on one machine and does nothing if it dies. Kubernetes works from a *desired state*: the Deployment keeps the requested number of replicas running (self-healing), can scale to more replicas with one command, spreads them over several nodes, and a Service gives them one stable address with load balancing. Rolling updates replace pods gradually with health checks, so a new version can be released without downtime and rolled back with `kubectl rollout undo`. Probes, resource limits and Secrets are part of the configuration. The price is extra complexity – more YAML, more concepts and a cluster to run – which is worth it for applications that need high availability and scaling, but is overkill for a single small container.
