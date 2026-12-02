// =============================================================================
// LAB 6 - async processing and executor tuning
//
// An open model: a fixed arrival rate (RATE requests per second). Each request is
// POST /api/async/reports?ms=200. The server returns 202 at once and runs the job later
// on the reportExecutor. A full queue returns 503, which is an expected answer here.
//
// Run one case by hand (from perf-app/labs/lab6, with the app running on port 8080):
//   k6 run -e RATE=100 -e DURATION=30s lab6-async.js
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const RATE = parseInt(__ENV.RATE || '100', 10);             // requests per second offered
const DURATION = __ENV.DURATION || '30s';                   // measured window
const WORK_MS = __ENV.WORK_MS || '200';                     // how long each job takes

export const options = {
  scenarios: {
    submit: {
      executor: 'constant-arrival-rate',
      rate: RATE,
      timeUnit: '1s',
      duration: DURATION,
      preAllocatedVUs: 50,
      maxVUs: 300,
    },
  },
  thresholds: {
    'http_req_duration{scenario:submit}': ['p(95)<500'],   // the accept call itself must be quick
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

export default function () {
  const res = http.post(`${BASE_URL}/api/async/reports?ms=${WORK_MS}`, null, {
    tags: { endpoint: 'submit' },
    responseCallback: http.expectedStatuses(202, 503),
  });
  check(res, { 'status is 202 or 503': (r) => r.status === 202 || r.status === 503 });
}
