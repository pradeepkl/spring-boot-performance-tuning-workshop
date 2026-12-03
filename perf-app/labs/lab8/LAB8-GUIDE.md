# Lab 8: Deploy perf-app on Kubernetes and reach it from a browser

**Duration:** about 45 minutes
**Works with:** an EKS cluster, `kubectl`, a browser, the image `docker.io/classpathio/perf-app:latest`
**Builds on:** Lab 7 (the k6 load tests), since you will send load to the deployed app

You type every command yourself. Each one is explained after it.

---

## 1. Objective

Run perf-app as a Kubernetes Deployment with two replicas, put a Service in front of it, and expose it through the NGINX ingress controller at the host `orders.classpath.io`. At the end you open the endpoints in a browser.

---

## 2. What you will learn

1. Explain the three layers: **Deployment** (runs the pods), **Service** (a stable address inside the cluster), **Ingress** (routes outside HTTP traffic by host name).
2. Read a Deployment's replicas, probes and resource requests and limits.
3. Install an ingress controller and find its external address.
4. Map a host name to a load balancer, and test it before DNS is ready.
5. Check the app's health and endpoints from a browser and from `curl`.

---

## 3. Files

```
perf-app/labs/lab8/
├── LAB8-GUIDE.md          <- this guide
└── k8s/
    ├── deployment.yaml    <- 2 pods of the image, with probes and resource limits
    ├── service.yaml       <- ClusterIP Service: port 80 to the container's 8080
    └── ingress.yaml       <- host orders.classpath.io to the Service, via the nginx class
```

---

## 4. Prerequisites

```bash
kubectl version --client
kubectl config current-context     # expect ...@perf-demo-eks.ap-south-1.eksctl.io
kubectl get nodes                  # expect 2 nodes, STATUS Ready
```

- If the context is not the lab cluster, run `aws eks update-kubeconfig --region ap-south-1 --name perf-demo-eks`.
- The image must be on Docker Hub: `docker.io/classpathio/perf-app:latest`.

---

## 5. Procedure

Run every command from `perf-app/labs/lab8`.

```bash
cd perf-app/labs/lab8
```

### Step 1: deploy the app

```bash
kubectl apply -f k8s/deployment.yaml
```

- `kubectl apply` creates or updates the objects in the file. Running it again changes nothing if the file is the same.
- The Deployment asks for 2 pods (`replicas: 2`). If one dies, the Deployment starts a new one.
- `image: docker.io/classpathio/perf-app:latest` is the image the pods run.
- `readinessProbe` calls `/actuator/health` every 5 s. A pod gets traffic only after the probe passes.
- `livenessProbe` restarts a pod whose health check keeps failing.
- `requests` (250m CPU, 512Mi memory) is what the scheduler reserves. `limits` (1 CPU, 1Gi) is the ceiling. Going over the memory limit gets the pod killed (OOMKilled).

Check the pods:

```bash
kubectl rollout status deployment/perf-app
kubectl get pods -l app=perf-app -o wide
```

- `rollout status` waits until both pods are ready.
- `-l app=perf-app` selects pods with that label. `-o wide` shows the node and pod IP.

### Step 2: create the Service

```bash
kubectl apply -f k8s/service.yaml
kubectl get svc perf-app
```

- `type: ClusterIP` gives the Service an address that only works inside the cluster.
- `selector: app: perf-app` sends traffic to any pod with that label. Pods come and go; the Service address stays.
- `port: 80` is the port callers use. `targetPort: http` is the container port named `http` (8080).

### Step 3: install the NGINX ingress controller

This step needs the ingress controller. Run it once per cluster.

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.1/deploy/static/provider/aws/deploy.yaml
kubectl -n ingress-nginx rollout status deployment/ingress-nginx-controller
```

- The first command installs the controller, its RBAC rules, and an `IngressClass` named `nginx`.
- `provider/aws` makes the controller's Service a Network Load Balancer on AWS.
- `rollout status` waits until the controller pod is ready.

### Step 4: create the Ingress

```bash
kubectl apply -f k8s/ingress.yaml
kubectl get ingress perf-app
```

- `ingressClassName: nginx` tells the nginx controller to handle this Ingress.
- `host: orders.classpath.io` means the rule only matches requests whose `Host` header is `orders.classpath.io`.
- `path: /` with `pathType: Prefix` sends every path under `/` to the Service, so `/api/...` and `/actuator/...` all reach the app.
- `backend.service.name: perf-app` and `port.name: http` point to the Service from step 2.

### Step 5: find the load balancer address

```bash
kubectl -n ingress-nginx get svc ingress-nginx-controller \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}{"\n"}'
```

- Reads the hostname AWS gave the load balancer. It can take a minute or two after step 3.
- Save the value. You need it in step 6.

Look up its IP address, which you will also need:

```bash
dig +short <hostname-from-above> | head -1
```

### Step 6: point the name at the load balancer

**In production**, the owner of `classpath.io` adds a DNS record:

```
orders.classpath.io   CNAME   <hostname-from-step-5>
```

**For this lab**, before DNS is ready, map the name on your own computer. Edit the hosts file:

```bash
sudo nano /etc/hosts
```

Add one line, using the IP address from step 5:

```
<ip-from-step-5>   orders.classpath.io
```

Remove that line when you are done with the lab.

### Step 7: test from the terminal

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://orders.classpath.io/actuator/health
```

- `-s` runs silently. `-o /dev/null` discards the body. `-w "%{http_code}\n"` prints only the status. Expect `200`.

```bash
curl -s http://orders.classpath.io/api/orders/1
```

- Returns one order in JSON. The id is random in the lab, so use any id from 1 to 10,000.

### Step 8: open the endpoints in a browser

Open these addresses. Each one is a GET request, so the browser can call it directly.

| Address | What it shows |
|---|---|
| `http://orders.classpath.io/actuator/health` | App health: `"status":"UP"` |
| `http://orders.classpath.io/api/orders/42` | One order, read from the database |
| `http://orders.classpath.io/api/orders/slow` | An order list with a slow query (Day 2 topic) |
| `http://orders.classpath.io/api/slow?delayMs=500` | A request that holds a thread for 500 ms |
| `http://orders.classpath.io/api/cpu` | A CPU-heavy request (Day 1 topic) |
| `http://orders.classpath.io/api/locked` | A request that waits on a shared lock |
| `http://orders.classpath.io/api/report` | A report request |
| `http://orders.classpath.io/actuator/prometheus` | The raw metrics that Prometheus will scrape |

Two endpoints need extra steps:
- `/api/async/reports` takes a `POST`, so use `curl -X POST`.
- `/api/io` calls a second copy of the app (the downstream service). The lab cluster has no downstream copy, so it returns an error. That is expected.

### Step 9: see the pods behind the Service

```bash
kubectl get endpoints perf-app
kubectl logs -l app=perf-app --tail=5
```

- `get endpoints` lists the pod IPs the Service sends traffic to. Expect two.
- `logs -l` shows the last lines from each pod. Refresh the browser and check that both pods receive requests.

---

## 6. Questions

1. Delete one pod with `kubectl delete pod <name>`. What happens to the Service and to browser requests during the restart?
2. Why does the Service have a stable address when the pods do not?
3. The request has `Host: orders.classpath.io`. What would happen to a request with `Host: example.com`?
4. The readiness probe is `/actuator/health`. What is the difference between readiness and liveness, and what happens if you point readiness at a path that returns 404?

---

## 7. Clean up

```bash
kubectl delete -f k8s/ingress.yaml -f k8s/service.yaml -f k8s/deployment.yaml
```

- Deletes the objects from this lab. The ingress controller stays, because other labs may use it.
- Remove the `orders.classpath.io` line from `/etc/hosts` (step 6).

---

## 8. Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Browser shows the wrong site or a 404 | The `Host` header is not `orders.classpath.io` | Check the hosts file or the DNS record |
| Ingress has no address | The ingress controller is not installed, or the load balancer is still starting | Run step 3 and wait for the hostname |
| Pods stay `0/1 Ready` | The readiness probe fails, usually because the app is still starting | Check `kubectl describe pod` and the logs |
| Pods show `ImagePullBackOff` | The image name is wrong or Docker Hub is not reachable | Check `image:` in `deployment.yaml` |
| The Service has no endpoints | The Service selector does not match the pod labels | Compare `selector` in `service.yaml` with `labels` in `deployment.yaml` |
