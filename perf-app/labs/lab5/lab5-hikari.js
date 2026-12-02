// =============================================================================
// LAB 5 - HikariCP pool sizing
//
// An open model: a fixed arrival rate (RATE requests per second). Each request calls
// GET /api/orders/slow?seconds=SECONDS, which holds one HikariCP connection on the
// database for about SECONDS. The pool is the limit: when RATE x hold time is more than
// POOL, requests queue for a connection.
//
// Run one case by hand (from perf-app/labs/lab5, with the mysql profile running):
//   k6 run -e RATE=80 -e SECONDS=0.2 -e DURATION=30s lab5-hikari.js
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const RATE = parseInt(__ENV.RATE || '30', 10);              // requests per second offered
const DURATION = __ENV.DURATION || '30s';                   // measured window
const SECONDS = __ENV.SECONDS || '0.2';                     // time the query holds a connection

export const options = {
  scenarios: {
    lookup: {
      executor: 'constant-arrival-rate',
      rate: RATE,
      timeUnit: '1s',
      duration: DURATION,
      preAllocatedVUs: 50,
      maxVUs: 500,
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    'http_req_duration{scenario:lookup}': ['p(95)<1000'],
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

export default function () {
  const res = http.get(`${BASE_URL}/api/orders/slow?seconds=${SECONDS}`, {
    tags: { endpoint: 'slow' },
    timeout: '30s',
  });
  check(res, { 'status is 200': (r) => r.status === 200 });
}
