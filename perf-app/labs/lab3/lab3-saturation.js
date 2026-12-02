// =============================================================================
// LAB 3 - Tomcat saturation
//
// An open model: a fixed arrival rate (RATE requests per second), so the server
// cannot slow the test down. When the server runs out of worker threads, the
// achieved rate stops following the offered rate, and that is the ceiling.
//
// Run one case by hand (from perf-app/lab3-work):
//   k6 run -e RATE=300 -e THREADS=50 -e DURATION=30s lab3-saturation.js
//
// THREADS must match the maxThreads the server was started with
// (labs/lab3/restart-main.sh). It is used only to compute the expected ceiling.
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const RATE = parseInt(__ENV.RATE || '300', 10);            // requests per second offered
const DURATION = __ENV.DURATION || '30s';                   // measured window
const DELAY_MS = parseInt(__ENV.DELAY_MS || '200', 10);    // how long each request holds a thread
const THREADS = parseInt(__ENV.THREADS || '200', 10);      // maxThreads the server was started with

export const options = {
  scenarios: {
    saturate: {
      executor: 'constant-arrival-rate',
      rate: RATE,
      timeUnit: '1s',
      duration: DURATION,
      preAllocatedVUs: 200,
      maxVUs: 1000,
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    'http_req_duration{scenario:saturate}': ['p(95)<500'],
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

export default function () {
  const res = http.get(`${BASE_URL}/api/slow?delayMs=${DELAY_MS}`, {
    tags: { endpoint: 'slow' },
  });
  check(res, { 'status is 200': (r) => r.status === 200 });
}

// Theoretical ceiling in requests per second: threads / seconds each thread is held.
export function expectedCeiling() {
  return THREADS / (DELAY_MS / 1000);
}
