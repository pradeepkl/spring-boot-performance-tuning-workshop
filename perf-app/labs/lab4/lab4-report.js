// =============================================================================
// LAB 4 - JVM heap and garbage collection
//
// A closed model: a fixed number of users (VUS). Each user waits for a response
// before it sends the next request. /api/report builds about ROWS x 1 KB of
// strings on every request, so the JVM must keep all of them alive at once.
// Change the heap and the collector on the server, not in this file
// (labs/lab4/restart-jvm.sh).
//
// Run one case by hand (from perf-app/labs/lab4):
//   k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const VUS = parseInt(__ENV.VUS || '20', 10);           // concurrent users
const DURATION = __ENV.DURATION || '30s';              // measured window
const ROWS = parseInt(__ENV.ROWS || '20000', 10);      // rows per response (about 40 MB nominal at 20000)

export const options = {
  // A closed model: each user waits for its response before the next request.
  // When GC slows the server, the users slow down with it, so the arrival
  // rate falls. Lab 3 used an open model, where the rate does not fall.
  scenarios: {
    report: { executor: 'constant-vus', vus: VUS, duration: DURATION },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    'http_req_duration{scenario:report}': ['p(95)<1000'],
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

export default function () {
  const res = http.get(`${BASE_URL}/api/report?rows=${ROWS}`, { tags: { endpoint: 'report' } });
  check(res, { 'status is 200': (r) => r.status === 200 });
}
