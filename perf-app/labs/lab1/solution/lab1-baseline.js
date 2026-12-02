// Lab 1 — Baseline under load
//
// Hits GET /api/orders/{id} with random ids (1..10000) using a staged ramp:
//   warm-up -> ramp-up -> steady state -> ramp-down
// and reports throughput (TPS), response-time percentiles (p50/p95/p99) and error rate.
//
// Run:
//   k6 run lab1-baseline.js
// Optional overrides (environment variables):
//   BASE_URL=http://localhost:8080  STEADY_VUS=20  STEADY_DURATION=2m  MAX_ORDER_ID=10000  THINK_MS=0

import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const STEADY_VUS = parseInt(__ENV.STEADY_VUS || '20', 10);
const STEADY_DURATION = __ENV.STEADY_DURATION || '2m';
const MAX_ORDER_ID = parseInt(__ENV.MAX_ORDER_ID || '10000', 10);
const THINK_MS = parseInt(__ENV.THINK_MS || '0', 10);

export const options = {
  stages: [
    { duration: '20s', target: 5 },              // warm-up: JIT compiles, pools fill
    { duration: '30s', target: STEADY_VUS },     // ramp-up
    { duration: STEADY_DURATION, target: STEADY_VUS }, // steady state: the measurement window
    { duration: '15s', target: 0 },              // ramp-down
  ],
  thresholds: {
    // Lab targets. Participants can tighten or relax these and discuss the result.
    http_req_failed: ['rate<0.01'],     // less than 1% errors
    http_req_duration: ['p(95)<500'],   // p95 under 500 ms
  },
  // Show the percentiles we care about in the end-of-test summary.
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
  tags: { lab: 'lab1-baseline' },
};

export default function () {
  const id = Math.floor(Math.random() * MAX_ORDER_ID) + 1;
  const res = http.get(`${BASE_URL}/api/orders/${id}`, {
    tags: { endpoint: 'order-by-id' },
  });

  check(res, {
    'status is 200': (r) => r.status === 200,
    'body has id': (r) => r.status === 200 && r.json('id') === id,
  });

  if (THINK_MS > 0) {
    sleep(THINK_MS / 1000);
  }
}
