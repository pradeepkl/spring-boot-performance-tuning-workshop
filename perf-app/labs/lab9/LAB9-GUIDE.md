# Lab 9: See the app's metrics on a Grafana dashboard

**Duration:** about 30 minutes
**Works with:** `kubectl`, your namespace from Lab 8, `curl`, `k6`
**Builds on:** Lab 8 (your perf-app Deployment, Service, Ingress and HPA) and Lab 7 (k6)

Spring Boot publishes its metrics at `/actuator/prometheus`. Prometheus collects them, and Grafana draws them as graphs. You tell Prometheus where your app is, then watch your own numbers on the shared dashboard while you generate load.

You deploy the manifests yourself, in your own namespace. Your instructor runs Prometheus and Grafana, and shows the dashboard in a browser. You do not install anything on the cluster.

---

## 1. Objective

Connect your perf-app to Prometheus with a ServiceMonitor, generate load, and find your namespace on the Grafana dashboard. At the end you can name the panels that show latency, heap, CPU, replicas and request rate, and say what each one tells you.

---

## 2. What you will learn

1. Explain how **Prometheus** finds a target: a **ServiceMonitor** selects Services by label and names the path to scrape.
2. Read the raw metrics from `/actuator/prometheus` and find a histogram.
3. Explain **p50, p90 and p95** latency, and why an average hides slow requests.
4. Read heap, CPU, request rate and replica graphs together, and see what load does to each.
5. Use a namespace filter to show one participant's app on a shared dashboard.

---

## 3. Files

```
perf-app/labs/lab9/
├── LAB9-GUIDE.md                    <- this guide
└── monitoring/
    ├── servicemonitor.yaml          <- you apply this in your namespace (step 3)
    ├── dashboard.json               <- the Grafana dashboard (your instructor loads it)
    ├── dashboard-configmap.yaml     <- the same dashboard as a ConfigMap (instructor)
    └── values.yaml                  <- Prometheus and Grafana settings (instructor)
```

Only `servicemonitor.yaml` is yours. The other files belong to the instructor's monitoring setup.

---

## 4. What your instructor has set up

- Prometheus and Grafana in the `monitoring` namespace. Grafana is at `http://grafana.classpath.in`.
- Prometheus scrapes ServiceMonitors in every namespace, so yours is picked up as soon as you apply it.
- The perf-app dashboard, titled "perf-app: Spring Boot performance (Lab 9)", with a **namespace** picker at the top.

Prometheus keeps its data in memory for 6 hours. If it restarts, the graphs start again from zero.

---

## 5. Prerequisites

Complete Lab 8 first. Your perf-app pods must be running:

```bash
kubectl config view --minify -o jsonpath='{..namespace}{"\n"}'   # expect your namespace
export NS=$(kubectl config view --minify -o jsonpath='{..namespace}')
export BASE=http://orders.classpath.in/$NS
kubectl get pods -n $NS -l app=perf-app      # expect 2 pods, both 1/1 Running
curl -s -o /dev/null -w "%{http_code}\n" $BASE/actuator/health    # expect 200
```

- The `NS` and `BASE` variables are the same as in Lab 8.
- If `curl` cannot reach `$BASE` from your network, skip the `curl` and `k6` steps and follow your instructor's demo. Steps 3 and 4 still work with `kubectl`.

Run every command below from `perf-app/labs/lab9`:

```bash
cd perf-app/labs/lab9
```

---

## 6. Procedure

### Step 1: look at the raw metrics

```bash
curl -s $BASE/actuator/prometheus | head -20
curl -s $BASE/actuator/prometheus | grep '^http_server_requests_seconds_count' | head -5
```

- `/actuator/prometheus` is plain text, one metric per line, in the Prometheus format.
- A line such as `http_server_requests_seconds_count{uri="/api/cpu",...} 42.0` is a counter: the number of requests so far to that URI. Prometheus turns counters into rates.
- `http_server_requests_seconds_bucket` lines are histogram buckets. Prometheus uses them to calculate percentiles such as p95.

Refresh the first `curl`, after a call to `$BASE/api/cpu`. The counter goes up.

### Step 2: see what the pods expose

```bash
kubectl get svc perf-app -n $NS -o yaml | grep -A3 "ports:"
kubectl get endpoints perf-app -n $NS
```

- The Service has a port named `http`. Prometheus scrapes that port.
- `get endpoints` lists the two pod IPs behind the Service. Prometheus scrapes each pod, not the Service address, so it sees each pod's own counters.

### Step 3: tell Prometheus to scrape your app

```bash
kubectl apply -n $NS -f monitoring/servicemonitor.yaml
kubectl get servicemonitor perf-app -n $NS
```

Open `monitoring/servicemonitor.yaml` and read it first:

- `selector: matchLabels: app: perf-app` picks the Service that has this label. Your Service in step 2 has it.
- `port: http` is the Service port name to scrape.
- `path: /actuator/prometheus` is the URL on each pod.
- `interval: 15s` is how often Prometheus collects.

The ServiceMonitor is a Kubernetes object, so `kubectl apply -n $NS` puts it in your namespace. Prometheus scrapes every ServiceMonitor, in every namespace, so you do not need to change anything else.

Within about a minute, your instructor sees two targets for your namespace on the Prometheus page, both `UP`. Ask your instructor to confirm this.

### Step 4: generate load

From a second terminal, send a mix of requests to your app. This k6 script uses the same endpoints as the dashboard panels, so each graph shows something:

```bash
k6 run -e BASE=$BASE - <<'EOF'
import http from 'k6/http';
const BASE = __ENV.BASE;
export const options = {
  scenarios: { mix: { executor: 'constant-arrival-rate', rate: 150, timeUnit: '1s', duration: '6m', preAllocatedVUs: 100, maxVUs: 400 } },
};
export default function () {
  const r = Math.random();
  if (r < 0.5) http.get(`${BASE}/api/cpu`);
  else if (r < 0.8) http.get(`${BASE}/api/slow?delayMs=${100 + Math.floor(Math.random() * 700)}`);
  else http.get(`${BASE}/api/report`);
}
EOF
```

- `/api/cpu` is CPU-heavy: it moves the CPU graph and the replica count.
- `/api/slow` holds a thread for 100 to 800 ms: it moves the p90 and p95 graphs.
- `/api/report` allocates memory: it moves the heap graph.
- `rate: 150` sends 150 requests per second, whatever the pods do.

While the test runs, watch the replicas:

```bash
watch -n 15 "kubectl get hpa perf-app -n $NS; kubectl get pods -n $NS -l app=perf-app"
```

The HPA adds pods when average CPU goes above 30%, as in Lab 8. Expect the pod count to rise above 2.

### Step 5: find your namespace on the dashboard

Your instructor opens the dashboard and selects the namespace picker:

1. Open the dashboard "perf-app: Spring Boot performance (Lab 9)".
2. Select your namespace in the **Namespace** picker at the top. Your namespace appears once Prometheus has collected data from your pods.
3. Set the time range to the last 30 minutes.

The panels show:

| Panel | What to look for |
|---|---|
| Request rate | Requests per second, one line per endpoint. It should follow your k6 rate of 150. |
| Latency percentiles | p50, p90 and p95. p50 stays low; p90 and p95 rise with `/api/slow`. |
| Server errors | 5xx per second. Some errors can appear while new pods start. |
| JVM heap used vs max | Heap rises and falls as garbage is collected. |
| GC pause time | Average pause per collection. Long pauses show up as latency. |
| Threads | JVM threads and Tomcat busy threads. Busy threads near the max mean queuing. |
| HikariCP connections | Database connections in use, the maximum, and waiting requests. |
| CPU usage | Process CPU, where 1.0 is one full core. |
| Replicas | HPA desired pods and available pods. |

**Expected:** request rate near 150 req/s, p95 above 1 s once `/api/slow` is busy, CPU rising, and the replica count rising from 2 as the HPA scales.

### Step 6: read the numbers together

Answer these from the dashboard, not from memory:

1. What is the p50 and what is the p95? Why does the p95 matter more than the average?
2. When did the replica count start to rise? What happened to CPU and latency just before?
3. Did the heap go up and stay up, or go up and come down? What would a heap that only goes up suggest?
4. Compare your namespace with another participant's. Why does the dashboard use a namespace filter instead of separate dashboards?

---

## 7. Questions

1. Why does the ServiceMonitor select a Service and not the pods directly?
2. A histogram is in the metrics. Why can Prometheus calculate p95 from it, but not from a plain average?
3. Prometheus keeps data in memory. What do you lose if the Prometheus pod restarts, and why is that acceptable for this lab?
4. What would you change in `values.yaml` to keep the data for 24 hours?

---

## 8. Clean up

```bash
kubectl delete -n $NS -f monitoring/servicemonitor.yaml
```

- Removes your ServiceMonitor. Prometheus stops scraping your app. The Lab 8 objects stay until you delete them as well.

---

## 9. Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| Your namespace is missing from the picker | The ServiceMonitor is missing, or the pods have not been scraped yet | Apply `servicemonitor.yaml`, wait a minute, and ask the instructor to refresh |
| `servicemonitor.yaml` applied to the wrong namespace | Nothing is scraped for your app, and the other namespace gets a second target | Run `kubectl config view --minify` and check the namespace, then delete and reapply |
| Graphs are flat | No load is reaching the app | Check `curl $BASE/actuator/health`, then run the k6 step again |
| Graphs look empty after a restart | Prometheus keeps data in memory, so a restart clears it | Generate load again |
| p95 is much higher than p50 | Some requests are slow, often on `/api/slow`. This is what the lab shows | Look at the request rate panel per endpoint to find which one |
| The replica count does not change | CPU is below the 30% target, so the HPA does not scale | Raise the load, as in Lab 8 step 7 |
