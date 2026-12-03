# SportWSB on Killercoda – step by step

Playground: <https://killercoda.com/playgrounds/scenario/kubernetes>
(a real 2-node cluster: `controlplane` + `node01`). Log in, open the link, and wait until the terminal shows a prompt.

Copy-paste each block into the Killercoda terminal. Take a screenshot at every **📸 SCREENSHOT** marker.

---

## 0. Get the project and deploy it

Download my repository (it contains the `k8s/` manifests):

```bash
git clone https://github.com/ozdal35/CACA_Azure.git
```

Go into the project folder:

```bash
cd CACA_Azure
```

Create everything (Secret, Postgres Deployment + Service, app Deployment + NodePort Service) in one go:

```bash
kubectl apply -f k8s/
```

Show the cluster nodes (there are 2 machines: control plane and worker):

```bash
kubectl get nodes -o wide
```

Watch the pods start. Run it again until both are `Running` and `1/1` (the app first waits for the DB in its `Init` step, which takes ~30–60 s):

```bash
kubectl get pods -o wide
```

📸 **SCREENSHOT 1** – `kubectl get nodes -o wide` and `kubectl get pods -o wide` (both pods Running, NODE column shows where each runs).

Show the services (the app is exposed on NodePort 30517):

```bash
kubectl get svc
```

📸 **SCREENSHOT 2** – `kubectl get svc` showing `sportwsb-app` `5000:30517/TCP`.

## 1. Open the app in the browser

Top-right menu (☰) → **Traffic / Ports** → type `30517` in the custom port field → **Access**. A new tab opens the SportWSB store.

📸 **SCREENSHOT 3** – SportWSB page with the product list and "version 1.0" in the footer.

Optional: add `/health` to the URL in that tab – it shows `{"database":"connected","status":"ok"}`.

📸 **SCREENSHOT 4** – the `/health` page.

---

## Experiment 1 – Self-healing

List the pods and copy the full name of the **sportwsb-app-…** pod:

```bash
kubectl get pods
```

Delete that pod (replace the name with yours, e.g. `sportwsb-app-7c9d8f6b5-abcde`) – we simulate a crash:

```bash
kubectl delete pod sportwsb-app-XXXXXXXXXX-XXXXX
```

Look again – the Deployment already created a NEW pod with a different name (AGE a few seconds):

```bash
kubectl get pods
```

📸 **SCREENSHOT 5** – before/after: old pod name, the delete command, and the new pod with a new name and small AGE.

## Experiment 2 – Scaling

Ask Kubernetes for 3 copies of the app instead of 1:

```bash
kubectl scale deployment sportwsb-app --replicas=3
```

See the 3 app pods and on which node each runs (wait until all are `1/1 Running`):

```bash
kubectl get pods -o wide
```

📸 **SCREENSHOT 6** – 3 `sportwsb-app` pods Running, with their IPs and NODE.

Show how the Service spreads traffic – `Endpoints:` lists the 3 pod IPs:

```bash
kubectl describe service sportwsb-app
```

Show the same list of pod IPs behind the Service in short form:

```bash
kubectl get endpoints sportwsb-app
```

📸 **SCREENSHOT 7** – `describe service` (Type NodePort, NodePort 30517, 3 Endpoints) and `get endpoints` with 3 IP:5000 entries.

## Experiment 3 – Rolling update

Change the app version to 2.0 – this creates a new pod template, so Kubernetes replaces pods one by one (maxSurge 1, maxUnavailable 0 = no downtime):

```bash
kubectl set env deployment/sportwsb-app APP_VERSION=2.0
```

Follow the update until it says "successfully rolled out":

```bash
kubectl rollout status deployment/sportwsb-app
```

📸 **SCREENSHOT 8** – `rollout status` output ("Waiting for deployment … N of 3 updated replicas…" then "successfully rolled out").

Show the list of revisions of the Deployment (revision 1 = version 1.0, revision 2 = version 2.0):

```bash
kubectl rollout history deployment/sportwsb-app
```

Show the ReplicaSets: the old one is scaled down to 0, the new one has 3 pods:

```bash
kubectl get rs
```

📸 **SCREENSHOT 9** – `rollout history` (2 revisions) and `get rs` (old RS 0/0/0, new RS 3/3/3).

Refresh the browser tab from step 1 – the footer now says **version 2.0**.

📸 **SCREENSHOT 10** – SportWSB page with "version 2.0".

## Finally – the event log

Show everything that happened in the cluster, oldest first (Killing, Scheduled, Pulled, Created, Started, ScalingReplicaSet…):

```bash
kubectl get events --sort-by='.metadata.creationTimestamp'
```

📸 **SCREENSHOT 11** – the events list (scroll so the `Killing` of the deleted pod, `ScalingReplicaSet` for the scale-up and the rolling update are visible; take 2 screenshots if needed).

Tip: to save all outputs into a file you can copy, add `| tee -a ~/outputs.txt` to any command, then run `cat ~/outputs.txt`.
