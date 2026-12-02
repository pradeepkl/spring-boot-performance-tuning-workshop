// LAB 4 - JVM and GC: reference solution
// Closed model: a fixed number of users. /api/report allocates heavily on every request.
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const VUS = parseInt(__ENV.VUS || '20', 10);
const DURATION = __ENV.DURATION || '30s';
const ROWS = parseInt(__ENV.ROWS || '20000', 10);     // about 1 KB of strings per row per request

export const options = {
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
