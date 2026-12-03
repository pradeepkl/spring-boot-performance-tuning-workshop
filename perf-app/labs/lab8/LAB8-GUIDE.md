# Lab 8: Deploy perf-app to your own namespace and reach it from a browser

**Duration:** about 45 minutes
**Works with:** `kubectl`, your namespace on the shared lab cluster, the image `docker.io/classpathio/perf-app:latest`
**Builds on:** Lab 7 (the k6 load tests), since you will send load to your deployed app

You deploy the manifests yourself, in your own namespace. You do not install anything on the cluster. Your instructor has already set up the cluster, the ingress controller and the load balancer. Each command is explained after it.

---

## 1. Objective

Deploy perf-app into your namespace as a Deployment with two replicas, put a Service in front of it, and route your own path (`/<your-namespace>`) to it through the shared NGINX ingress at `orders.classpath.in`. At the end you test the endpoints, and watch the app scale under load.

---

## 2. What you will learn

1. Explain the three layers: **Deployment** (runs the pods), **Service** (a stable address inside the cluster), **Ingress** (routes outside HTTP traffic to a Service, here by path).
2. Read a Deployment's replicas, probes, and resource requests and limits.
3. Use a namespace to keep your objects separate from other participants'.
4. Check your app with `curl` and a browser, using your path.
5. Watch a HorizontalPodAutoscaler add pods under load.

---

## 3. Files

```
perf-app/labs/lab8/
├── LAB8-GUIDE.md          <- this guide
└── k8s/
    ├── deployment.yaml    <- 2 pods of the image, with probes and resource limits
    ├── service.yaml       <- ClusterIP Service: port 80 to the container's 8080
    ├── ingress.yaml       <- your path (/<namespace>) on orders.classpath.in to the Service (has a __NS__ placeholder)
    └── hpa.yaml           <- autoscaler: 2 to 10 pods, scales on CPU (step 7)
```

---

## 4. What your instructor has set up

You do not need to do these. They are listed so you know what your manifests depend on.

- The EKS cluster, with Fargate profiles that run pods in each participant namespace.
- The AWS Load Balancer Controller and the NGINX ingress controller, shared by everyone. The ingress class is named `nginx`.
- A DNS record, `orders.classpath.in`, that points to the shared load balancer.
- A kubeconfig that lets you work only in your own namespace.

Every participant shares the host `orders.classpath.in`. Each one is separated by a path, `/<namespace>`.

---

## 5. Prerequisites

Set your namespace on the kubeconfig context. Use the namespace your instructor gave you:

```bash
kubectl config set-context --current --namespace=<your-namespace>
```

Then read it back into two variables for this terminal:

```bash
export NS=$(kubectl config view --minify -o jsonpath='{..namespace}')
export BASE=http://orders.classpath.in/$NS
echo "namespace: $NS  base URL: $BASE"
```

- `set-context --current --namespace` makes your namespace the default for every `kubectl` command in this context. The manifests do not name a namespace, so `kubectl apply` puts them there.
- `NS` is your namespace, read back from the context. Every command below also passes it with `-n`, so it works even in a terminal where the context was not set.
- `BASE` is the address of your app, for example `http://orders.classpath.in/user-1`.
- If `echo` shows `default`, or nothing, stop and set the namespace again. Your objects must not land in `default`.

Check that you can work in your namespace:

```bash
kubectl version --client
kubectl auth can-i create deployments -n $NS      # expect yes
kubectl auth can-i create ingresses -n $NS        # expect yes
kubectl get pods -n $NS                           # expect "No resources found" at first
```

- `auth can-i` asks the cluster whether you are allowed to do the action in your namespace. Expect `yes` for both.
- If you get `no`, ask your instructor for the right kubeconfig.

Run every command below from `perf-app/labs/lab8`:

```bash
cd perf-app/labs/lab8
```

---

## 6. Procedure

### Step 1: deploy the app

```bash
kubectl apply -n $NS -f k8s/deployment.yaml
kubectl rollout status deployment/perf-app -n $NS
kubectl get pods -n $NS -l app=perf-app -o wide
```

- `kubectl apply -n $NS` creates the objects in your namespace. Running it again changes nothing if the file is the same.
- `replicas: 2` asks for two pods. If one dies, the Deployment starts a new one.
- `image: docker.io/classpathio/perf-app:latest` is the image the pods run.
- `readinessProbe` calls `/actuator/health` every 5 s. A pod receives traffic only after the probe passes.
- `livenessProbe` restarts a pod whose health check keeps failing.
- `requests` (250m CPU, 512Mi memory) is what the scheduler reserves. `limits` (1 CPU, 1Gi) is the ceiling. Going over the memory limit gets the pod killed (OOMKilled).
- `rollout status` waits until both pods are ready. `-l app=perf-app` selects your pods by label.

The pods show `Pending` for a minute or two while Fargate starts them. That is normal.

### Step 2: create the Service

```bash
kubectl apply -n $NS -f k8s/service.yaml
kubectl get svc perf-app -n $NS
```

- `type: ClusterIP` gives the Service an address that only works inside the cluster.
- `selector: app: perf-app` sends traffic to any pod with that label. Pods come and go; the Service address stays.
- `port: 80` is the port callers use. `targetPort: http` is the container port named `http` (8080).

### Step 3: create the Ingress with your path

The file has a placeholder, `__NS__`. Replace it with your namespace while applying:

```bash
sed "s/__NS__/$NS/" k8s/ingress.yaml | kubectl apply -n $NS -f -
kubectl get ingress perf-app -n $NS
```

- `sed "s/__NS__/$NS/"` replaces the placeholder with your namespace, and prints the result. The file on disk is unchanged.
- `kubectl apply -f -` reads the manifest from the pipe, rather than from a file.
- `ingressClassName: nginx` makes the shared NGINX controller handle this Ingress.
- `host: orders.classpath.in` is the shared host. Every participant's Ingress uses it.
- `path: /<your-namespace>(/|$)(.*)` matches your path, and only your path. `/user-1` matches, but `/user-10` does not, because the path must end there or continue with `/`.
- `rewrite-target: /$2` removes the prefix before the request reaches the app. `/user-1/api/cpu` reaches the app as `/api/cpu`, so the app's own paths do not change.

### Step 4: test your path

```bash
curl -s -o /dev/null -w "%{http_code}\n" $BASE/actuator/health
curl -s $BASE/api/orders/1
```

- `-s` runs silently. `-o /dev/null` discards the body. `-w "%{http_code}\n"` prints only the status. Expect `200`.
- `/api/orders/1` returns one order in JSON. The id is random in the lab, so any id from 1 to 10,000 works.

If you get a `404`, check that the path matches `$NS` exactly, and that the ingress shows the right path:

```bash
kubectl get ingress perf-app -n $NS -o jsonpath='{.spec.rules[0].http.paths[0].path}{"\n"}'
```

### Step 5: open the endpoints in a browser

Open these addresses. Each one is a GET request, so the browser can call it directly.

| Address | What it shows |
|---|---|
| `$BASE/actuator/health` | App health: `"status":"UP"` |
| `$BASE/api/orders/42` | One order, read from the database |
| `$BASE/api/slow?delayMs=500` | A request that holds a thread for 500 ms |
| `$BASE/api/cpu` | A CPU-heavy request (Day 1 topic) |
| `$BASE/api/locked` | A request that waits on a shared lock |
| `$BASE/api/report` | A report request |
| `$BASE/actuator/prometheus` | The raw metrics that Prometheus will scrape |

To see the values, print the addresses with `echo` and paste them into the browser, for example `echo $BASE/actuator/health`. Two endpoints need extra steps:
- `/api/async/reports` takes a `POST`, so use `curl -X POST $BASE/api/async/reports`.
- `/api/io` calls a second copy of the app (the downstream service). The lab does not run that copy, so it returns `500`. That is expected.
- `/api/orders/slow` is not on this deployment. Its controller only exists on the `mysql` profile, and the lab uses the default H2 database. The request is matched by `/api/orders/{id}` and returns `400`, because `slow` is not a number. You will use this endpoint in the Day 2 MySQL lab.

### Step 6: see the pods behind the Service

```bash
kubectl get endpoints perf-app -n $NS
kubectl logs -n $NS -l app=perf-app --tail=5
```

- `get endpoints` lists the pod IPs the Service sends traffic to. Expect two.
- `logs -l` shows the last lines from each pod. Call an endpoint in step 4 or 5 and check that the requests appear in the logs.

### Step 7: scale the app automatically under load

The autoscaler adds pods when the average CPU of the pods goes above its target. On Fargate, each new pod gets its own capacity, so no node has to be added first.

```bash
kubectl apply -n $NS -f k8s/hpa.yaml
kubectl get hpa perf-app -n $NS
```

- `minReplicas: 2` and `maxReplicas: 10` set the range the autoscaler can use.
- `averageUtilization: 30` is the CPU target, as a percentage of each pod's CPU request (250m). The lab uses 30% so that scaling is visible at lab load. Production usually uses 60 to 70%.
- `scaleUp` can add up to 4 pods every 30 seconds. `scaleDown` waits 120 seconds before removing pods, so brief dips do not cause flapping.

Generate load on your path, from a second terminal. This uses the CPU-heavy endpoint, so the requests are real work for the pods. The script is the same as in Lab 7, with the base URL passed in:

```bash
k6 run -e BASE=$BASE - <<'EOF'
import http from 'k6/http';
const BASE = __ENV.BASE;
export const options = {
  scenarios: { cpu: { executor: 'constant-arrival-rate', rate: 200, timeUnit: '1s', duration: '5m', preAllocatedVUs: 60, maxVUs: 400 } },
};
export default function () { http.get(`${BASE}/api/cpu`); }
EOF
```

- `-e BASE=$BASE` passes your base URL into the script as `__ENV.BASE`.
- `constant-arrival-rate` sends 200 requests per second, whatever the pods do, as in Lab 7.
- `rate: 200` and `duration: '5m'` set the load and its length.
- `preAllocatedVUs` and `maxVUs` give k6 enough virtual users to keep the rate up while requests are slow.
- `-` tells k6 to read the script from the heredoc.

Watch the autoscaler and the pods in another terminal:

```bash
watch -n 15 "kubectl get hpa perf-app -n $NS; kubectl get pods -n $NS -l app=perf-app -o wide"
```

**Expected:** the CPU target rises above 30%, and replicas go from 2 to 3, then 4 or more. After the load stops, replicas drop back to 2 after about 2 minutes. Pods run on Fargate, which you can see in the `NODE` column.

A few requests may fail while new pods start. That is what you measure in this step.

---

## 7. Questions

1. Delete one of your pods with `kubectl delete pod <name> -n $NS`. What happens to the Service and to requests during the restart?
2. Why does the Service have a stable address when the pods do not?
3. Every participant's ingress uses the host `orders.classpath.in`. How does the shared controller decide which namespace's app to send a request to?
4. The readiness probe is `/actuator/health`. What is the difference between readiness and liveness, and what happens if you point readiness at a path that returns 404?

---

## 8. Clean up

```bash
kubectl delete -n $NS ingress/perf-app service/perf-app deployment/perf-app hpa/perf-app
```

- Deletes only the objects from this lab, in your namespace. The shared ingress controller and the load balancer stay for the other participants.

---

## 9. Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `kubectl` commands show objects from another namespace, or none | You left out `-n $NS` | Add `-n $NS`, or check that `echo $NS` shows your namespace |
| `__NS__` is still in the ingress | You applied `k8s/ingress.yaml` directly, not through `sed` | Use the `sed` command from step 3 |
| `404` from `$BASE` | The path does not match your namespace, or the ingress is missing | Check `echo $BASE`, and the ingress path from step 4 |
| The path works but returns the wrong app | Another participant's path was typed by mistake | Check `echo $NS` before you test |
| Ingress has no address | The shared ingress is not ready yet | Wait a minute, then ask the instructor |
| Pods stay `0/1 Ready` | The readiness probe fails, usually because the app is still starting | Check `kubectl describe pod -n $NS` and the logs |
| Pods show `ImagePullBackOff` | The image name is wrong or Docker Hub is not reachable | Check `image:` in `deployment.yaml` |
| The Service has no endpoints | The Service selector does not match the pod labels | Compare `selector` in `service.yaml` with `labels` in `deployment.yaml` |
| Pods stay `Pending` for a long time | Fargate is starting a new capacity unit, or your namespace has no Fargate profile | Wait a minute; if it continues, ask the instructor |
| The HPA shows a target but the replicas do not change | The CPU stays below the target plus 10%, so Kubernetes does not scale | Raise the load, or check the `averageUtilization` in `hpa.yaml` |
