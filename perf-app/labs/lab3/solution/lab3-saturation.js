// LAB 3 - Tomcat saturation: reference solution
// Open-model load: a fixed arrival rate, so the server cannot slow the test down.
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const RATE = parseInt(__ENV.RATE || '300', 10);            // requests per second offered
const DURATION = __ENV.DURATION || '30s';
const DELAY_MS = parseInt(__ENV.DELAY_MS || '200', 10);    // time each request holds a thread
const THREADS = parseInt(__ENV.THREADS || '200', 10);      // maxThreads of the server (for the ceiling)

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
  const res = http.get(`${BASE_URL}/api/slow?delayMs=${DELAY_MS}`);
  check(res, { 'status is 200': (r) => r.status === 200 });
}

// Theoretical ceiling: threads / time each thread is held (requests per second).
export function expectedCeiling() {
  return THREADS / (DELAY_MS / 1000);
}
