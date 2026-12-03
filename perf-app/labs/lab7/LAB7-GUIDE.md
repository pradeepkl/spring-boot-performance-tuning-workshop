# Lab 7: k6 Scenarios (closed vs open load, executors and options)

**Duration:** about 30 minutes. Each run takes 20 to 120 seconds, and most of the time goes to reading the output.
**Works with:** the `labs/lab7` folder, k6, a running perf-app
**Builds on:** Lab 3 (the Tomcat ceiling formula)

You type every command yourself. Each one is explained after it, so you know what each argument does and why it is there.

---

## 1. Objective

Run the same application with k6 under different load models and executors. Pass each executor its options, read the results, and decide which executor answers which question.

---

## 2. What you will learn

1. Explain a **closed** model (fixed users, each waiting for a reply) and an **open** model (fixed arrival rate).
2. Choose between `constant-vus` and `constant-arrival-rate` for a given question.
3. Pass options to k6 with `-e`, and save a run's summary with `--summary-export`.
4. Read **achieved**, **dropped** and **p95** from the k6 output.
5. Find the **saturation point** with a stepped rate, and compare it with the Lab 3 formula.

---

## 3. Files

```
perf-app/
├── labs/lab7/
│   ├── LAB7-GUIDE.md          <- this guide
│   └── lab7-scenarios.js      <- the k6 scenario. Complete. One file, four executors.
└── lab7-work/                 <- you create it in step 0; your summaries are saved here
    └── results/
```

`lab7-scenarios.js` reads its settings from `-e` options. You do not edit it.

---

## 4. Two load models

Every k6 test is one of these two models. The model decides what the server is allowed to do to the test.

| | **Closed model** | **Open model** |
|---|---|---|
| What is fixed | The number of users (virtual users, VUs) | The number of requests per second |
| What a user does | Sends a request, waits for the reply, pauses (think time), sends the next request | Requests start on a clock, whatever the server is doing |
| When the server slows down | Each user waits longer, so the rate **falls** | The rate **does not change**; requests queue up or get dropped |
| Where overload shows | As **latency** (users wait longer) | As **achieved below offered**, and as **dropped iterations** |
| k6 executors | `constant-vus`, `ramping-vus` | `constant-arrival-rate`, `ramping-arrival-rate` |
| Use it to answer | "How many users can the site serve?" | "Can the server handle N requests per second?" |

**Little's law** links the two: **requests in flight = arrival rate × time per request**. At 200 req/s and 0.2 s per request, about 40 requests are in flight at any moment.

**Why it matters.** Suppose a server takes 1 s per request, and you have 50 users with no think time. The most the users can ask for is 50 req/s. If the server slows to 2 s, the users slow down with it, and you still see a number, just a smaller one. An open test at 50 req/s would keep sending 50 req/s and show the queue growing. A closed test hides the problem; an open test shows it. Choose the model that matches how the real traffic arrives.

---

## 5. constant-vus or constant-arrival-rate?

| Question | Executor | Why |
|---|---|---|
| How does the server behave with 50 people using it, each with pauses? | `constant-vus` | Users pause between actions, so the rate depends on them |
| Can the server keep up with 200 requests per second? | `constant-arrival-rate` | The rate is the thing you are testing |
| What is the most this server can serve? | `ramping-arrival-rate` (open, stepped) | Stepping past the limit makes the limit visible |
| How many users fit before latency gets bad? | `ramping-vus` (closed, stepped) | Users ramp up and down, and you read the latency at each level |

**Rule of thumb:** use an open executor when you know the traffic rate (requests per second) and want to know whether the server keeps up. Use a closed executor when you know the number of users and want to model their behaviour, including their pauses.

---

## 6. Procedure

Work from the `labs/lab7` folder. Every command below is run from there.

```bash
cd perf-app/labs/lab7
```

### Step 0: check the tools and create the output folder

```bash
k6 version
```

- `k6 version` prints the installed k6 version (v2.x). If it says `command not found`, run `export PATH="$HOME/bin:$PATH"` and try again.

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/api/orders/1
```

- `curl -s` runs silently. `-o /dev/null` throws away the body. `-w "%{http_code}\n"` prints only the HTTP status. Expect `200`.

```bash
mkdir -p ../../lab7-work/results
```

- `mkdir -p` creates the folder and its parents, and does nothing if they exist. `../../lab7-work/results` is the output folder for your summaries.

For the stepped runs in steps 4 and 5, check the server's thread pool size, since the expected ceiling depends on it:

```bash
curl -s localhost:8080/actuator/metrics/tomcat.threads.config.max
```

- The reply contains `"value":200.0` for the default app. The ceiling is `maxThreads / (DELAY_MS / 1000)`. With 200 threads and 200 ms per request, that is 200 / 0.2 = **1,000 req/s**.

---

### Step 1: closed model, fixed users (`constant-vus`)

```bash
k6 run \
  -e SCENARIO=constant-vus \
  -e VUS=50 \
  -e DURATION=60s \
  -e THINK_S=1 \
  --summary-export ../../lab7-work/results/constant-vus-summary.json \
  lab7-scenarios.js
echo "exit code: $?"
```

| Argument | What it does |
|---|---|
| `k6 run` | Runs the test script |
| `-e SCENARIO=constant-vus` | Tells the script which executor to use. The script builds only this one scenario. |
| `-e VUS=50` | 50 virtual users. Each one runs the loop in parallel. |
| `-e DURATION=60s` | The test runs for 60 seconds. |
| `-e THINK_S=1` | Each user pauses 1 second after each reply. This is think time: it makes users behave like people, and it sets the rate. |
| `--summary-export ...json` | Writes the totals to a JSON file. This is your artifact for this run. |
| `lab7-scenarios.js` | The script that defines the requests, the executor and the thresholds. |
| `echo "exit code: $?"` | Prints the exit code. `0` means every threshold passed. `99` means a threshold was crossed. |

**Expected:** about 50 req/s, because 50 users each send about one request per second (1 s pause plus a fast reply).

**Look at:** `http_reqs` (achieved rate) and `http_req_duration` p(95).

---

### Step 2: closed model, users ramp up and down (`ramping-vus`)

```bash
k6 run \
  -e SCENARIO=ramping-vus \
  -e VU_STAGES="20s:10,40s:50,20s:0" \
  --summary-export ../../lab7-work/results/ramping-vus-summary.json \
  lab7-scenarios.js
echo "exit code: $?"
```

| Argument | What it does |
|---|---|
| `-e SCENARIO=ramping-vus` | Uses the executor that changes the number of users over time. |
| `-e VU_STAGES="20s:10,40s:50,20s:0"` | Three stages, each written `duration:target users`. For 20 s the users rise to 10. For 40 s they rise to 50 and hold. For 20 s they fall to 0. |
| `--summary-export` | Saves the summary (same as step 1). |

**Expected:** about 80 seconds of run, and an achieved rate well below step 1, because most of the run is spent ramping.

**Look at:** the rate over the whole run. Ramping makes the average lower than the peak.

---

### Step 3: open model, fixed rate (`constant-arrival-rate`)

```bash
k6 run \
  -e SCENARIO=constant-arrival-rate \
  -e RATE=200 \
  -e DURATION=60s \
  -e PRE_VUS=50 \
  -e MAX_VUS=300 \
  --summary-export ../../lab7-work/results/constant-arrival-rate-summary.json \
  lab7-scenarios.js
echo "exit code: $?"
```

| Argument | What it does |
|---|---|
| `-e SCENARIO=constant-arrival-rate` | Uses the executor that starts a fixed number of requests every second. |
| `-e RATE=200` | Start 200 requests per second, whatever the server does. There is no think time. |
| `-e DURATION=60s` | Run for 60 seconds. |
| `-e PRE_VUS=50` | Start with 50 virtual users ready to send. k6 needs one VU per request in progress. |
| `-e MAX_VUS=300` | If more VUs are needed, k6 may create up to 300. If it reaches 300 and still cannot start a request, it records a **dropped iteration**. |

**Expected:** achieved close to 200 req/s, and no dropped iterations on this server.

**Compare with step 1:** both runs give roughly the same rate here, because the server is fast. Step 4 shows the difference.

---

### Step 4: the same server, slower. Open model at three rates

This step uses the slow endpoint. Each request holds a Tomcat thread for 200 ms, so the ceiling is about 1,000 req/s. Run the three commands in order, and fill in the table at the end of the lab.

```bash
k6 run -e SCENARIO=constant-arrival-rate -e ENDPOINT=slow -e DELAY_MS=200 \
  -e RATE=800 -e DURATION=20s -e PRE_VUS=200 -e MAX_VUS=1000 \
  --summary-export ../../lab7-work/results/open-800-summary.json lab7-scenarios.js
echo "exit code: $?"

k6 run -e SCENARIO=constant-arrival-rate -e ENDPOINT=slow -e DELAY_MS=200 \
  -e RATE=1000 -e DURATION=20s -e PRE_VUS=200 -e MAX_VUS=1000 \
  --summary-export ../../lab7-work/results/open-1000-summary.json lab7-scenarios.js
echo "exit code: $?"

k6 run -e SCENARIO=constant-arrival-rate -e ENDPOINT=slow -e DELAY_MS=200 \
  -e RATE=1200 -e DURATION=20s -e PRE_VUS=200 -e MAX_VUS=1000 \
  --summary-export ../../lab7-work/results/open-1200-summary.json lab7-scenarios.js
echo "exit code: $?"
```

| Argument | What it does |
|---|---|
| `-e ENDPOINT=slow` | Sends requests to `/api/slow?delayMs=200` instead of the order lookup. Each request holds a thread for 200 ms. |
| `-e DELAY_MS=200` | The hold time for each request, in milliseconds. It sets the ceiling together with the thread count. |
| `-e RATE=800` / `1000` / `1200` | The offered rate for each run. |
| `-e PRE_VUS=200` | 200 virtual users ready. Each slow request keeps its VU for about 0.2 s, so 200 req/s needs about 40 VUs in flight. |
| `-e MAX_VUS=1000` | Up to 1,000 VUs. Needed because above the ceiling, requests queue and VUs stay busy. |

**Expected:**
- **800 req/s:** achieved about 800, p95 near 200 ms, no dropped iterations. The server keeps up.
- **1,000 req/s:** achieved close to the ceiling, p95 starting to rise.
- **1,200 req/s:** achieved stuck near 1,000, p95 much higher, and dropped iterations. The server cannot keep up.

Fill in the table at the end of this step.

---

### Step 5: the same slow endpoint, stepped rate (`ramping-arrival-rate`)

```bash
k6 run \
  -e SCENARIO=ramping-arrival-rate \
  -e ENDPOINT=slow \
  -e DELAY_MS=200 \
  -e START_RATE=50 \
  -e RATE_STAGES="20s:200,20s:500,20s:800,20s:1000,20s:1200,20s:0" \
  -e PRE_VUS=200 \
  -e MAX_VUS=1000 \
  --summary-export ../../lab7-work/results/ramping-arrival-rate-summary.json \
  lab7-scenarios.js
echo "exit code: $?"
```

| Argument | What it does |
|---|---|
| `-e SCENARIO=ramping-arrival-rate` | Uses the executor that changes the rate over time. |
| `-e START_RATE=50` | Starts at 50 requests per second. |
| `-e RATE_STAGES="20s:200,20s:500,..."` | Each stage is `duration:target rate`. The rate moves in a straight line from one target to the next. The last stage ends at 0. |

**Expected:** the run exits with `99`, because p95 goes above the 500 ms threshold. That is the intended result: the threshold tells you the server has passed its limit. The summary still shows the numbers.

Step 4 and step 5 do the same job. Step 4 gives you a fixed-rate reading at each level. Step 5 shows the whole ramp in one run, with the same options as the executor you will use for a real stepped test.

---

### Step 6: closed model on the slow endpoint

This step shows why a closed model can hide overload.

```bash
k6 run -e SCENARIO=constant-vus -e ENDPOINT=slow -e DELAY_MS=200 \
  -e VUS=250 -e DURATION=30s -e THINK_S=0 \
  --summary-export ../../lab7-work/results/closed-slow-summary.json lab7-scenarios.js
echo "exit code: $?"
```

| Argument | What it does |
|---|---|
| `-e VUS=250` | 250 users, more than the 200 threads on the server. |
| `-e THINK_S=0` | No pause between requests. Each user sends the next request as soon as the last one returns. |

**Expected:** achieved near the ceiling (about 1,000 req/s), and **no dropped iterations**. The extra users wait in line, so the overload appears as **higher latency**, not as dropped requests.

**Compare with step 4, 1,200 req/s:** the open run reports dropped requests and an achieved rate that stops at the ceiling. The closed run reports waiting users. Both are the same server under overload.

---

## 7. Your results

Copy the numbers from each run's output. In the k6 summary:
- **achieved** is the `http_reqs` line, rate per second.
- **p95** is `p(95)` on the `http_req_duration` line.
- **dropped** is the `dropped_iterations` line. If it is missing, the count is zero.
- **exit code** is the value printed by `echo "exit code: $?"`.

| Step | Executor and model | Offered | Achieved (req/s) | p95 (ms) | Dropped | Exit code |
|---|---|---|---|---|---|---|
| 1 | constant-vus, closed | ~50 (users with 1 s think) | | | | |
| 2 | ramping-vus, closed | 10 → 50 → 0 users | | | | |
| 3 | constant-arrival-rate, open | 200 | | | | |
| 4a | constant-arrival-rate, open, slow | 800 | | | | |
| 4b | constant-arrival-rate, open, slow | 1,000 | | | | |
| 4c | constant-arrival-rate, open, slow | 1,200 | | | | |
| 5 | ramping-arrival-rate, open, slow | 50 → 1,200 | | | | |
| 6 | constant-vus, closed, slow | 250 users, no think | | | | |

---

## 8. Questions

Answer these in your own words, using your table.

1. Step 1 and step 3 both look fine on this server. Which step would show a problem first if the server slowed down? Why?
2. In step 6, the closed run did not drop any requests. Where did the overload go?
3. A product owner says, "The site must serve 300 requests per second." Which executor would you use to test that, and why not the other one?
4. A colleague says, "Our test shows 50 users give 45 req/s, so the site handles 45 req/s." What is wrong with this conclusion?
5. In step 4, at which offered rate did the server stop keeping up? Compare it with the ceiling from the formula, and say whether they agree.

---

## 9. Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `-e SCENARIO=` is missing or misspelled | The script stops with `Unknown SCENARIO` | Use one of the four names exactly |
| `MAX_VUS` too small for an open run | k6 records dropped iterations, and the server looks fine | Raise `MAX_VUS` and check that dropped is 0 before you trust the rate |
| Think time on an open run | There is no effect, because the arrival clock sets the rate | Use `THINK_S` only with `constant-vus` and `ramping-vus` |
| Reading `echo "exit code"` as the summary | The exit code is one number; the metrics are in the output | Read the metrics from the output, and the pass or fail from the exit code |
| Two runs at the same time | The runs share the server and distort each other | Run one command at a time |
| Forgetting `ENDPOINT=slow` in step 4 or 5 | The test hits the order lookup, which does not saturate, so no knee appears | Check the command against the table in step 4 |
