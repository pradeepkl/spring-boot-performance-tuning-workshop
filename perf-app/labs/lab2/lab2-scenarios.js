// =============================================================================
// LAB 2 - the two waiting scenarios
//
// Choose one with -e SCENARIO=thread_wait or io_bound. labs/lab2/run-scenarios.sh
// runs both with 50 users for 30 s each and captures thread dumps during each run.
//   k6 run -e SCENARIO=thread_wait lab2-scenarios.js
//   k6 run -e SCENARIO=io_bound    lab2-scenarios.js
//
// thread_wait: GET /api/slow sleeps on the server for DELAY_MS.
// io_bound:    GET /api/io makes IO_CALLS sequential calls to the downstream
//              instance, each taking IO_DELAY_MS.
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const SCENARIO = __ENV.SCENARIO || 'thread_wait';        // thread_wait | io_bound
const VUS = parseInt(__ENV.VUS || '50', 10);             // concurrent virtual users
const DURATION = __ENV.DURATION || '30s';                 // measured window
const DELAY_MS = parseInt(__ENV.DELAY_MS || '200', 10);  // thread_wait: how long to sleep
const IO_CALLS = parseInt(__ENV.IO_CALLS || '3', 10);    // io_bound: downstream calls per request
const IO_DELAY_MS = parseInt(__ENV.IO_DELAY_MS || '100', 10); // io_bound: delay of each call

const EXEC = { thread_wait: 'threadWait', io_bound: 'ioBound' };
if (!EXEC[SCENARIO]) {
  throw new Error(`Unknown SCENARIO "${SCENARIO}". Use thread_wait or io_bound.`);
}

export const options = {
  scenarios: {
    [SCENARIO]: {
      executor: 'constant-vus',
      exec: EXEC[SCENARIO],
      vus: VUS,
      duration: DURATION,
    },
  },
  thresholds: {
    [`http_req_failed{scenario:${SCENARIO}}`]: ['rate<0.01'],
    [`http_req_duration{scenario:${SCENARIO}}`]: ['p(95)<1000'],
  },
};

// Scenario 1: thread_wait. The server sleeps for DELAY_MS.
export function threadWait() {
  const res = http.get(`${BASE_URL}/api/slow?delayMs=${DELAY_MS}`, {
    tags: { endpoint: 'slow' },
  });
  check(res, { 'thread_wait: status 200': (r) => r.status === 200 });
}

// Scenario 2: io_bound. The server makes IO_CALLS downstream calls, one after another.
export function ioBound() {
  const res = http.get(`${BASE_URL}/api/io?calls=${IO_CALLS}&delayMs=${IO_DELAY_MS}`, {
    tags: { endpoint: 'io' },
  });
  check(res, {
    'io_bound: status 200': (r) => r.status === 200,
    'downstream time matches': (r) =>
      r.status === 200 && r.json('downstreamSleptMs') === IO_CALLS * IO_DELAY_MS,
  });
}

// k6 needs a default export. It is not used because SCENARIO selects the exec function.
export default function () {}
