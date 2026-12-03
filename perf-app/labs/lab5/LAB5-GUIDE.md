# Lab 5: HikariCP Pool Sizing

**Duration:** about 25 minutes by hand. With the script, about 10 minutes of waiting, then your explanations.
**Works with:** the `labs/lab5` folder, k6, a terminal, the managed MySQL database (AWS RDS)
**Builds on:** Labs 1 to 4, and the Day 2 `mysql` profile

**Two ways to do this lab. Both give the same results record.**
- **Recommended: the script.** Section 7a runs every case and writes `$PERF/lab5-work/results.md`. You then write the explanations.
- **By hand.** Section 7b gives each step with its commands. Use it to understand each case, or to run one case again.

**Work from the `labs/lab5` folder.** Every command in this guide runs from there. The scripts find the rest of the project themselves.

---

## 1. Objective

Find out how the **connection pool size** decides whether an endpoint keeps up with its traffic, and use **Little's law** to choose a pool size before you test it.

The endpoint `GET /api/orders/slow?seconds=0.2` holds one database connection for about 0.2 seconds. This is what a slow query does to the pool: the connection is busy for the whole query, so it cannot serve another request.

You will:

- measure a baseline that the pool can serve,
- push the same endpoint to a rate the pool cannot serve, and watch requests queue for a connection,
- calculate the pool size from the measured hold time, apply it, and test that it works.

---

## 2. What you will learn

- **Little's law:** connections in use = arrival rate × hold time. It gives the number of connections the traffic needs.
- **Pool capacity:** pool size ÷ hold time. This is the most requests per second the pool can serve.
- **Queueing in the pool:** when the need is more than the pool, requests wait for a connection. The wait shows as `hikaricp_connections_pending` and as acquire time.
- **Connection timeout:** a request that waits longer than `connectionTimeout` fails, even though the database is healthy.
- **The limit moves:** a larger pool does not always help. Each connection is a database session, so the database has its own limit.

---

## 3. Key terms

| Term | Meaning in this lab |
|---|---|
| Hold time | How long one request keeps one connection from the pool: from the moment the request takes the connection until it gives it back. In this lab, that is the whole database transaction (see section 3a). |
| Arrival rate | Requests per second offered by k6 (`RATE`). |
| Active | Connections in use at this moment (`hikaricp_connections_active`). |
| Pending | Requests waiting for a connection (`hikaricp_connections_pending`). |
| Acquire time | How long a request waited for a connection (`hikaricp_connections_acquire_seconds`). |
| Usage time | How long a connection was held per use (`hikaricp_connections_usage_seconds`). This is the measured hold time. |
| Timeout | A request that gave up waiting after `connectionTimeout` (`hikaricp_connections_timeout_total`). |
| Dropped iterations | k6 could not start a request on time, because it had no virtual user free. |

---

## 3a. How the pool capacity is calculated

**Hold time** is the time one request keeps one connection. It starts when the request takes a connection from the pool, and it ends when the request gives the connection back. Hikari measures this as the **usage time** (`hikaricp_connections_usage_seconds`).

In this lab, the endpoint runs its query inside one transaction (`@Transactional` on `SlowQueryService`). So the connection is taken when the transaction starts and returned when it commits. The hold time therefore includes:

- the database work: `SELECT SLEEP(0.2)` runs on RDS for 0.2 s,
- the network round trip from your laptop to RDS, once for each statement,
- the transaction start and commit.

It does **not** include the time a request spends waiting for a connection (that is acquire time), or the time Tomcat and JSON take outside the transaction.

**Pool capacity** is the most requests per second the pool can serve, if every connection is always busy:

```
pool capacity (req/s) = pool size ÷ hold time (s)
```

Each connection serves one request at a time. A pool of 10 with a hold time of 0.35 s can start a new request every 0.35 s on each connection, so it finishes 10 ÷ 0.35 = 28.6 requests per second. Requests that arrive faster than that wait in the queue.

**Little's law** gives the other direction: the number of connections the traffic needs.

```
connections needed = arrival rate (req/s) × hold time (s)
```

At 80 req/s and 0.35 s, 80 × 0.35 = 28 connections are busy on average. A pool of 10 cannot hold 28, so the queue grows.

Two points to keep in mind:

- The **capacity** is a ceiling, not a target. As the pool nears its capacity, waits grow quickly, so keep headroom (the fix in this lab uses about 1.4 times the connections needed).
- The **hold time is not fixed.** It rises under load (this lab measured about 0.30 s in the baseline and about 0.35 s in the fix run), because more connections compete for the same database. Use the measured value from the run, not the 0.2 s you asked for.

---

## 4. Files you will use

| File | What it is |
|---|---|
| `LAB5-GUIDE.md` | This guide. |
| `run-hikari-lab.sh` | Runs all three cases and writes `results.md`. |
| `restart-hikari.sh` | Restarts the main instance on the `mysql` profile with a chosen pool size. Used by the runner, and by hand. |
| `lab5-hikari.js` | The k6 scenario. A constant arrival rate on `/api/orders/slow`. |
| `$PERF/lab5-work/` | Created by the scripts. Holds the results and logs. |

The endpoint is in `perf-app/src/main/java/com/training/perf/db/`:
`SlowQueryController.java` (the URL) and `SlowQueryService.java` (the query). Both exist only on the `mysql` profile, so Labs 1 to 4 on H2 do not see them.

---

## 5. Key classes and settings

| Setting | Value in this lab | Where |
|---|---|---|
| Pool name | `perf-hikari` | `application-mysql.properties` |
| Pool size (`maximumPoolSize` and `minimumIdle`) | 10 for the baseline and overload; 40 for the fix | set by `restart-hikari.sh` |
| `connectionTimeout` | 5000 ms | set by `restart-hikari.sh` |
| Query | `SELECT SLEEP(:seconds)` | `SlowQueryService.java` |
| Hold time requested | 0.2 s | `SECONDS` in the runner |
| Load | 30 s per case, constant arrival rate | `lab5-hikari.js` |

The pool settings are set on the command line when the app starts, so you never edit a Java file in this lab.

---

## 6. Prerequisites

Check each item before you start:

```bash
java -version                     # expect: openjdk version "21..."
k6 version                        # expect: k6 v2.x
lsof -nP -iTCP:8080 -sTCP:LISTEN  # expect no output: port 8080 must be free
```

- **k6** must be installed. The install steps are in the Lab 1 guide, section 5.
- **Port 8080** must be free. The restart script stops the main instance it started, but it does not stop other processes on 8080.
- **Database settings.** The app reads the RDS connection from `~/.config/perf-lab/mysql.env`, outside the repository. This file is not in Git, so **you must create it on your own machine**. Each participant does this once:

  ```bash
  mkdir -p ~/.config/perf-lab
  cp labs/lab5/mysql.env.example ~/.config/perf-lab/mysql.env
  chmod 600 ~/.config/perf-lab/mysql.env
  nano ~/.config/perf-lab/mysql.env      # replace the <...> values with the ones from your trainer
  ```

  The file must set `MYSQL_HOST`, `MYSQL_PORT`, `MYSQL_DB`, `MYSQL_USER` and `MYSQL_PASSWORD`. Ask your trainer for the host and password. Do not paste the password into a shared document. Check the file with `ls -l ~/.config/perf-lab/mysql.env`; it must show `-rw-------`.
- **The database must be running.** Check with `aws rds describe-db-instances --db-instance-identifier perf-lab-mysql --query 'DBInstances[0].DBInstanceStatus'`. Expect `"available"`.
- **Your IP must be allowed** on the database security group (TCP 3306). If the app cannot connect, see Troubleshooting.

Build the app once:

```bash
export PERF=/full/path/to/perf-app       # the folder that holds pom.xml
cd "$PERF" && ./mvnw clean package
```

Expect `BUILD SUCCESS`.

---

## 7. Procedure

### 7a. Recommended: run the whole lab with the script

**Before you start:** the jar is built, port 8080 is free, k6 is installed, and `~/.config/perf-lab/mysql.env` is set.

**Run it from the `labs/lab5` folder:**

```bash
cd labs/lab5
./run-hikari-lab.sh
```

The script runs three cases. It restarts the main instance only when the pool size changes:

| Case | Pool | Arrival rate | What it shows |
|---|---|---|---|
| `baseline` | 10 | 15 req/s | The pool keeps up. Requests rarely wait. |
| `overload` | 10 | 80 req/s | The pool is too small. Requests queue, then some time out. |
| `fix` | 40 | 80 req/s | The pool is large enough. Pending falls to a few requests at the peak, and no request times out. |

It takes about 10 minutes. Leave the terminal open. A threshold failure (exit code 99) is expected in `overload`, and the run is still recorded. The script stops only if the app does not start on the `mysql` profile.

**What it saves** (in `$PERF/lab5-work/`):
- `results.md`: the results record. Sections 1 to 4 are filled in from the runs. Section 5 is yours.
- `runs.tsv`: the settings and k6 exit code of each case.
- `<run>-k6.txt`: the k6 output for each case.
- `metrics-<run>.csv`: the Hikari metrics, sampled every 2 seconds.
- `app-<run>.log`: the application log for each case.

**View the record when the script finishes:**

```bash
cat $PERF/lab5-work/results.md
```

Then work through section 5 of `results.md` and answer the four questions (step 6, below).

Steps 1 to 6 below show what the script does, one step at a time.

---

### 7b. By hand: step by step

Use one terminal for the app and one for k6. Run the commands from `labs/lab5`.

#### Step 1: start the app and check the pool

```bash
./restart-hikari.sh 10 manual-pool10 5000
curl -s "localhost:8080/api/orders/slow?seconds=0.2"
curl -s localhost:8080/actuator/prometheus | grep 'hikaricp_connections_max{pool="perf-hikari"}'
```

Expect `"elapsedMs"` near 240 for one request on its own (the 200 ms query plus the round trip). Under load it rises, so use the measured hold time from step 3. Expect `hikaricp_connections_max` equal to 10.

#### Step 2: predict with Little's law

Write the prediction before you run the load. Use the hold time from step 1 (`elapsedMs`, in seconds).

```
connections needed = arrival rate × hold time
pool capacity      = pool size ÷ hold time
```

Worked example: a hold time of 0.35 s and an arrival rate of 80 req/s need 80 × 0.35 = 28 connections. A pool of 10 can serve 10 ÷ 0.35 = 28.6 req/s. Under load the hold time is longer than a single request (about 0.24 s when alone), because the round trip to RDS adds up when many requests run at once. Write your own numbers here:

```
hold time            = ______ s
connections needed   = ______ × ______ = ______
pool 10 capacity     = 10 ÷ ______ = ______ req/s
```

Which case do you predict will queue, and which will keep up?

> 

#### Step 3: baseline and overload

```bash
k6 run -e RATE=15 -e SECONDS=0.2 -e DURATION=30s lab5-hikari.js     # baseline, pool 10
./restart-hikari.sh 10 manual-overload 5000                        # same pool, new log
k6 run -e RATE=80 -e SECONDS=0.2 -e DURATION=30s lab5-hikari.js    # overload, pool 10
```

Note the k6 summary for each run: `http_req_duration` p95, `dropped_iterations`, and `http_req_failed`.

#### Step 4: read the Hikari metrics during overload

While the overload runs, in a third terminal:

```bash
while true; do curl -s localhost:8080/actuator/prometheus | grep -E '^hikaricp_connections_(active|pending|timeout_total)\{'; echo; sleep 2; done
```

Press `Ctrl+C` to stop it.

Watch `active` reach 10 and stay there, and `pending` grow. Count the timeouts when the run ends.

#### Step 5: fix the pool and run the same load again

Choose the pool size from the measured hold time, with some headroom. Then restart and run the same 80 req/s:

```bash
./restart-hikari.sh 40 manual-fix40 5000
k6 run -e RATE=80 -e SECONDS=0.2 -e DURATION=30s lab5-hikari.js
```

Check that `pending` falls to a few requests at its peak and that p95 falls well below the overload value. Some requests can still wait briefly, because the hold time rises under load.

#### Step 6: explain the results

Answer the four questions in section 5 of `results.md`, or in your own notes:

1. **Baseline.** How many connections were in use at once? How does that compare with the Little's law figure from step 2?
2. **Overload.** What happened to pending and acquire time? Why did some requests time out, and why did p95 look slow before they did?
3. **Fix.** Why did you choose that pool size? Did pending fall to near zero, and what was the peak active count?
4. **Beyond the fix.** If the pool were 200, what would the bottleneck become? Check the database limit with `SHOW VARIABLES LIKE 'max_connections';` (run it in a MySQL client, or ask your trainer).

---

## Results

Your `results.md` (or your notes from step 6) should show:
- the Little's law prediction for each case, next to the measured numbers,
- the peak `active` and `pending` for each case,
- the timeouts and dropped iterations for the overload,
- the fix's pending falling to a few requests at its peak, with no timeouts.

---

## 8. Reflection questions

1. Would more Tomcat threads fix the overload? Each waiting request already holds a thread, so the limit is the connection pool, not the thread pool.
2. Your pool is 40 and the database has room for more. Why not set it to 200?
3. The endpoint holds a connection for the whole query. What would change if the query took 2 seconds and the rate were 4 req/s?
4. Which number in this lab is the one you would watch in production, and what alert would you set on it?

---

## 9. Done when

- The baseline, overload and fix runs are complete, and `results.md` has sections 1 to 4 filled in.
- Your Little's law prediction is written down before the overload run, and you can say how close it was.
- You can say why `pending` grows when the pool is too small, and why it falls to near zero after the fix.

---

## 10. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `Missing ~/.config/perf-lab/mysql.env` or `database settings missing` | You have not created the file on this machine. Follow the setup in section 6 (copy `labs/lab5/mysql.env.example`, then fill in the values from your trainer). Run the scripts from the repository root or from `labs/lab5`. |
| `MYSQL_HOST or MYSQL_PASSWORD is empty` | The file exists but a value is missing or still a `<...>` placeholder. Open it with `nano ~/.config/perf-lab/mysql.env` and fill in every value. |
| `Main instance did not come up on MySQL` | Read `lab5-work/app-<run>.log`. Usually the database is not `available`, the security group does not allow your IP, or the password is wrong. |
| `Port 8080 was already in use` | Another perf-app is running. Stop it: `lsof -nP -iTCP:8080 -sTCP:LISTEN`, then `kill <pid>`. |
| `404` on `/api/orders/1` | On MySQL the seeded IDs do not start at 1. This lab uses `/api/orders/slow`, which needs no ID. |
| Overload shows no timeouts | The run may be too short for the connection timeout to fire. Check `pending` instead. |
| `k6 not found` | Install k6 (Lab 1 guide, section 5). |

---

## 11. Next step

Before you ship a pool size, write down the three numbers it depends on: the hold time, the peak arrival rate, and the database connection limit. A pool size with no rate and no hold time behind it is a guess.

---

## 12. Trainer notes

- **One database, many participants.** Participants share one RDS instance. Load from several laptops at once distorts the numbers. Run the lab one participant at a time, or give each participant an instance.
- **Hold time varies.** The round trip to RDS adds to the 0.2 s, and it differs by location. The runner measures the hold time, so the predictions use what the database really did.
- **The pool sizes are a teaching choice.** 10 is small enough to fail at 80 req/s (it can serve about 28 req/s). 40 gives about 1.4 times the connections the 80 req/s load needs. Check the arithmetic with the measured hold time before you change them.
- **Do not leave RDS running.** The instance is billable while it runs. Stop or delete it after the session.
