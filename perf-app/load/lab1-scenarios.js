// Lab 1 (extension) — Two load scenarios
//
//   thread_wait : requests hold a Tomcat thread while it sleeps (GET /api/slow).
//                 Expect: threads pile up, CPU stays LOW, latency rises once the pool is full.
//   io_bound    : each request makes 3 sequential calls to a downstream service (GET /api/io).
//                 Expect: CPU stays LOW, latency = sum of downstream waits, throughput capped by threads.
//
// Run one scenario, or both one after the other:
//   k6 run -e SCENARIO=thread_wait load/lab1-scenarios.js
//   k6 run -e SCENARIO=io_bound    load/lab1-scenarios.js
//   k6 run -e SCENARIO=both        load/lab1-scenarios.js      (default)
//
// Setup for io_bound: start a second instance of the app as the downstream service (see README).
//
// Tunables (environment variables):
//   BASE_URL=http://localhost:8080  VUS=100  DURATION=60s  DELAY_MS=200  IO_CALLS=3  IO_DELAY_MS=100

import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const SCENARIO = __ENV.SCENARIO || 'both';
const VUS = parseInt(__ENV.VUS || '100', 10);
const DURATION = __ENV.DURATION || '60s';
const DELAY_MS = parseInt(__ENV.DELAY_MS || '200', 10);
const IO_CALLS = parseInt(__ENV.IO_CALLS || '3', 10);
const IO_DELAY_MS = parseInt(__ENV.IO_DELAY_MS || '100', 10);

// Convert a k6 duration string such as "60s" or "2m" to seconds.
function toSeconds(d) {
  const n = parseFloat(d);
  return d.endsWith('m') ? n * 60 : n;
}

// When both run, io_bound starts after thread_wait has finished, plus a 10 s pause.
const gapSeconds = 10;
const threadWaitStart = 0;
const ioBoundStart = toSeconds(DURATION) + gapSeconds;

const allScenarios = {
  thread_wait: {
    executor: 'constant-vus',
    exec: 'threadWait',
    vus: VUS,
    duration: DURATION,
    startTime: `${threadWaitStart}s`,
    gracefulStop: '5s',
  },
  io_bound: {
    executor: 'constant-vus',
    exec: 'ioBound',
    vus: VUS,
    duration: DURATION,
    startTime: `${SCENARIO === 'both' ? ioBoundStart : 0}s`,
    gracefulStop: '5s',
  },
};

const selected = SCENARIO === 'both' ? ['thread_wait', 'io_bound'] : [SCENARIO];
for (const name of selected) {
  if (!allScenarios[name]) {
    throw new Error(`Unknown SCENARIO "${name}". Use thread_wait, io_bound or both.`);
  }
}

export const options = {
  scenarios: Object.fromEntries(selected.map((name) => [name, allScenarios[name]])),
  thresholds: {
    // Lab targets. Participants should discuss what happens when these are breached.
    'http_req_failed{scenario:thread_wait}': ['rate<0.01'],
    'http_req_duration{scenario:thread_wait}': ['p(95)<1000'],
    'http_req_failed{scenario:io_bound}': ['rate<0.01'],
    'http_req_duration{scenario:io_bound}': ['p(95)<1000'],
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

// Scenario 1: thread kept waiting. Tomcat thread sleeps for DELAY_MS, consuming no CPU.
export function threadWait() {
  const res = http.get(`${BASE_URL}/api/slow?delayMs=${DELAY_MS}`, {
    tags: { endpoint: 'slow' },
  });
  check(res, { 'thread_wait: status 200': (r) => r.status === 200 });
}

// Scenario 2: I/O bound. Each request waits on IO_CALLS downstream calls of IO_DELAY_MS each.
export function ioBound() {
  const res = http.get(`${BASE_URL}/api/io?calls=${IO_CALLS}&delayMs=${IO_DELAY_MS}`, {
    tags: { endpoint: 'io' },
  });
  check(res, { 'io_bound: status 200': (r) => r.status === 200 });
}
