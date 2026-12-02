# perf-app — Reference application for Spring Boot Performance & Scalability

A small Spring Boot 4.1 / Java 21 service with deliberately tunable endpoints. The labs use it to create
CPU, memory, GC, thread and database problems on demand.

## Requirements

- JDK 21 (`java -version`)
- k6 (for load tests in the labs)
- Docker — **optional**, only for the PostgreSQL profile

No Maven install is needed: use the included `./mvnw` wrapper.

## Build and run (default: in-memory H2)

```bash
cd perf-app
./mvnw clean package          # builds and runs the smoke tests
./mvnw spring-boot:run        # starts on http://localhost:8080
```

## Run with PostgreSQL (optional)

```bash
docker compose up -d
./mvnw spring-boot:run -Dspring-boot.run.profiles=postgres
```

## Endpoints

| Endpoint | Behaviour | Lab use |
|---|---|---|
| `GET /api/orders/{id}` | Controller → service → JPA → DB (ids 1..10000 seeded) | Baseline, request path |
| `GET /api/slow?delayMs=200` | Blocking sleep, holds a Tomcat thread (max 60 000 ms) | Tomcat saturation |
| `GET /api/cpu?iterations=20000` | Repeated SHA-256, CPU-bound (max 5 000 000) | CPU saturation, JFR |
| `GET /api/report?rows=20000` | Allocates about rows × 1 KB per request (max 200 000) | GC, heap sizing |
| `GET /api/locked?holdMs=20` | Serialises on one lock (max 5 000 ms) | Thread contention |
| `GET /api/io?calls=3&delayMs=100` | Makes sequential HTTP calls to the downstream service (needs port 8081, see below) | I/O-bound scenario |
| `GET /actuator/health` | Health with details | Sanity check |
| `GET /actuator/metrics` | Micrometer metric names | Observability |
| `GET /actuator/prometheus` | Prometheus scrape format | Observability |

Quick check:

```bash
curl -s localhost:8080/api/orders/1
curl -s "localhost:8080/api/slow?delayMs=100"
curl -s localhost:8080/actuator/health
```

## Downstream service (needed for the I/O-bound scenario)

`/api/io` calls a downstream service at `app.downstream.url` (default `http://localhost:8081`). The downstream is
a second instance of the same jar, which serves `/api/slow` on port 8081.

```bash
# Terminal 1 — main application (port 8080)
java -jar target/perf-app-0.0.1-SNAPSHOT.jar

# Terminal 2 — downstream service (port 8081)
java -jar target/perf-app-0.0.1-SNAPSHOT.jar --server.port=8081
```

Wait for `Seeded 10000 orders` in both logs before starting load.

## Load scenarios (k6)

Scripts are in `load/`. k6 must be installed (`k6 version`).

```bash
k6 run labs/lab1/solution/lab1-baseline.js                 # baseline (reference answer)
# participants: start from labs/lab1/starter and follow labs/lab1/LAB1-GUIDE.md
k6 run -e SCENARIO=thread_wait load/lab1-scenarios.js     # threads waiting (/api/slow)
k6 run -e SCENARIO=io_bound    load/lab1-scenarios.js     # I/O bound (/api/io, needs downstream)
k6 run -e SCENARIO=both        load/lab1-scenarios.js     # both, one after the other (default)
```

Useful variables: `VUS`, `DURATION`, `DELAY_MS`, `IO_CALLS`, `IO_DELAY_MS`, `BASE_URL`.

## Tunable settings

`src/main/resources/application.properties` sets Tomcat explicitly (`server.tomcat.threads.max`,
`server.tomcat.accept-count`, `server.tomcat.max-connections`, `server.tomcat.keep-alive-timeout`), so labs
can change them on the command line:

```bash
./mvnw spring-boot:run -Dspring-boot.run.arguments="--server.tomcat.threads.max=10"
```

Other useful properties: `app.seed.orders` (rows seeded at startup, `0` disables seeding) and
`spring.jpa.open-in-view` (kept `false`).

## Project layout

```
src/main/java/com/training/perf/
├── domain/   Order entity, repository, seeder, service, OrderView DTO
├── web/      OrderController
└── load/     SlowController, CpuController, ReportController, LockController
```
