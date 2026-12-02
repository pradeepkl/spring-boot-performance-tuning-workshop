// =============================================================================
// LAB 1 - Establish a baseline  (participant starter file)
//
// Complete every TODO below. Then run it with:
//   k6 run lab1-baseline.js
//
// The reference answer is in ../solution/lab1-baseline.js. Do not open it until
// you have tried each TODO yourself.
// =============================================================================
import http from 'k6/http';
import { check, sleep } from 'k6';

// ---- Given: settings you can change from the command line ------------------
const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const STEADY_VUS = parseInt(__ENV.STEADY_VUS || '20', 10);     // concurrent virtual users
const STEADY_DURATION = __ENV.STEADY_DURATION || '2m';         // length of the measured window
const MAX_ORDER_ID = parseInt(__ENV.MAX_ORDER_ID || '10000', 10); // seeded rows are 1..10000
const THINK_MS = parseInt(__ENV.THINK_MS || '0', 10);          // pause between requests

export const options = {
  // TODO 1 - Shape the load. Replace the empty array with four stages:
  //   a) warm-up:      20s, ramp to 5 users
  //   b) ramp-up:      30s, ramp to STEADY_VUS
  //   c) steady state: STEADY_DURATION, hold at STEADY_VUS   <- the measured window
  //   d) ramp-down:    15s, ramp to 0
  // Hint: each stage is { duration: '20s', target: 5 }.
  stages: [],

  // TODO 2 - Add pass/fail thresholds. Use these two keys:
  //   http_req_failed:   ['rate<0.01']     (less than 1% errors)
  //   http_req_duration: ['p(95)<500']     (95% of requests under 500 ms)
  // Question to answer: why is a threshold useful in a baseline run?
  thresholds: {},

  // TODO 3 - Make the end-of-test summary report p(99), not only p(95).
  // Include 'avg', 'med', 'p(90)', 'p(95)', 'p(99)' and 'max'.
  summaryTrendStats: ['avg', 'med', 'p(95)'],
};

export default function () {
  // TODO 4 - Choose a random order id between 1 and MAX_ORDER_ID (inclusive).
  // Hint: Math.floor(Math.random() * MAX_ORDER_ID) + 1
  const id = 1;

  const res = http.get(`${BASE_URL}/api/orders/${id}`, {
    tags: { endpoint: 'order-by-id' },
  });

  // TODO 5 - Add two checks inside check(res, { ... }):
  //   'status is 200'  -> res.status is 200
  //   'body has id'    -> the status is 200 AND res.json('id') equals id
  // Why do we check the body and not only the status code?
  check(res, {});

  // Given: optional think time between requests.
  if (THINK_MS > 0) {
    sleep(THINK_MS / 1000);
  }
}
