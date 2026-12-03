// =============================================================================
// LAB 7 - k6 scenarios: one file, four executors, chosen with -e SCENARIO=...
//
//   constant-vus          Fixed number of virtual users (closed model). Each user
//                         waits for a response, sleeps (think time), then repeats.
//   ramping-vus           The number of virtual users changes over stages.
//   constant-arrival-rate Fixed requests per second (open model). The server
//                         cannot slow the arrivals down.
//   ramping-arrival-rate  The requests per second change over stages. Used to step
//                         the load up until the server saturates.
//
// Run one scenario by hand (from perf-app/labs/lab7):
//   k6 run -e SCENARIO=constant-arrival-rate -e RATE=200 -e DURATION=60s lab7-scenarios.js
//
// Endpoints (ENDPOINT):
//   order  GET /api/orders/{id}           random id in 1..ORDER_COUNT (default)
//   slow   GET /api/slow?delayMs=DELAY_MS  each request holds a Tomcat thread
//
// Options (environment variables, all optional):
//   BASE_URL=http://localhost:8080  ENDPOINT=order  ORDER_COUNT=10000  DELAY_MS=200
//   VUS=50  DURATION=60s  THINK_S=1                      (constant-vus)
//   VU_STAGES="20s:10,40s:50,20s:0"                      (ramping-vus: duration:targetVUs)
//   RATE=200  PRE_VUS=50  MAX_VUS=300                    (constant-arrival-rate)
//   START_RATE=50  RATE_STAGES="20s:200,20s:1000,20s:0"  (ramping-arrival-rate: duration:targetRate)
//   For a stepped run that shows a knee, use ENDPOINT=slow and step past the ceiling
//   (THREADS / (DELAY_MS / 1000) = 200 / 0.2 = 1,000 req/s with the default server).
//   P95_MS=500  FAIL_RATE=0.01                           (thresholds)
// =============================================================================
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const SCENARIO = __ENV.SCENARIO || 'constant-vus';
const ENDPOINT = __ENV.ENDPOINT || 'order';
const ORDER_COUNT = parseInt(__ENV.ORDER_COUNT || '10000', 10);
const DELAY_MS = parseInt(__ENV.DELAY_MS || '200', 10);
const THINK_S = parseFloat(__ENV.THINK_S || '1');
const VUS = parseInt(__ENV.VUS || '50', 10);
const DURATION = __ENV.DURATION || '60s';
const VU_STAGES = __ENV.VU_STAGES || '20s:10,40s:50,20s:0';
const RATE = parseInt(__ENV.RATE || '200', 10);
const PRE_VUS = parseInt(__ENV.PRE_VUS || '50', 10);
const MAX_VUS = parseInt(__ENV.MAX_VUS || '1000', 10);
const START_RATE = parseInt(__ENV.START_RATE || '50', 10);
const RATE_STAGES = __ENV.RATE_STAGES || '20s:200,20s:500,20s:800,20s:1000,20s:1200,20s:0';
const P95_MS = parseInt(__ENV.P95_MS || '500', 10);
const FAIL_RATE = __ENV.FAIL_RATE || '0.01';

// "20s:10,40s:50" -> [{ duration: '20s', target: 10 }, { duration: '40s', target: 50 }]
function parseStages(s) {
  return s.split(',').map((part) => {
    const [duration, target] = part.split(':');
    return { duration, target: parseInt(target, 10) };
  });
}

const executors = {
  'constant-vus': {
    executor: 'constant-vus',
    vus: VUS,
    duration: DURATION,
  },
  'ramping-vus': {
    executor: 'ramping-vus',
    startVUs: 0,
    stages: parseStages(VU_STAGES),
    gracefulRampDown: '10s',
  },
  'constant-arrival-rate': {
    executor: 'constant-arrival-rate',
    rate: RATE,
    timeUnit: '1s',
    duration: DURATION,
    preAllocatedVUs: PRE_VUS,
    maxVUs: MAX_VUS,
  },
  'ramping-arrival-rate': {
    executor: 'ramping-arrival-rate',
    startRate: START_RATE,
    timeUnit: '1s',
    preAllocatedVUs: PRE_VUS,
    maxVUs: MAX_VUS,
    stages: parseStages(RATE_STAGES),
  },
};

if (!executors[SCENARIO]) {
  throw new Error(`Unknown SCENARIO "${SCENARIO}". Use one of: ${Object.keys(executors).join(', ')}`);
}

export const options = {
  scenarios: {
    [SCENARIO]: executors[SCENARIO],
  },
  thresholds: {
    [`http_req_duration{scenario:${SCENARIO}}`]: [`p(95)<${P95_MS}`],
    http_req_failed: [`rate<${FAIL_RATE}`],
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

export default function () {
  const url = ENDPOINT === 'slow'
    ? `${BASE_URL}/api/slow?delayMs=${DELAY_MS}`
    : `${BASE_URL}/api/orders/${1 + Math.floor(Math.random() * ORDER_COUNT)}`;
  const res = http.get(url, { tags: { endpoint: ENDPOINT } });
  check(res, { 'status is 200': (r) => r.status === 200 });

  // Think time only applies to the user-based (closed) scenarios. In an arrival-rate
  // scenario k6 starts requests on the clock, so a sleep would not change the rate.
  if (SCENARIO.endsWith('-vus') && THINK_S > 0) {
    sleep(THINK_S);
  }
}
