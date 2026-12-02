// =============================================================================
// LAB 4 - JVM and garbage collection  (participant starter file)
//
// Load the allocation-heavy endpoint /api/report at a fixed number of users.
// Change the heap and the collector on the server, not in this file.
//   k6 run -e VUS=20 -e ROWS=20000 lab4-report.js
//
// The reference answer is ../solution/lab4-report.js. Try each TODO first.
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

// ---- Given: settings -------------------------------------------------------
const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const VUS = parseInt(__ENV.VUS || '20', 10);           // concurrent users
const DURATION = __ENV.DURATION || '30s';              // measured window
const ROWS = parseInt(__ENV.ROWS || '20000', 10);      // rows per response (about 40 MB at 20000)

export const options = {
  // TODO 1 - A closed model: a scenario named 'report' with executor 'constant-vus',
  //          vus: VUS and duration: DURATION.
  //          Question: each user waits for a response before sending the next request.
  //          How does that change what the server does when GC slows it down?
  scenarios: {},

  // TODO 2 - Thresholds:
  //          http_req_failed: ['rate<0.01']
  //          'http_req_duration{scenario:report}': ['p(95)<1000']
  thresholds: {},

  // TODO 3 - Add 'p(99)' to summaryTrendStats. Keep 'avg', 'med', 'p(95)' and 'max'.
  summaryTrendStats: ['avg', 'med', 'p(95)', 'max'],
};

export default function () {
  // TODO 4 - GET `${BASE_URL}/api/report?rows=${ROWS}` and check the status is 200.
  //          Question: before you run, predict how many requests fail at a 256 MB heap,
  //          and write down the reason. Hint: 20 users, about 40 MB each.
}
