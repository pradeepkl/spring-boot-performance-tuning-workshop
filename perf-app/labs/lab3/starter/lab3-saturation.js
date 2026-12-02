// =============================================================================
// LAB 3 - Tomcat saturation  (participant starter file)
//
// Run with a fixed arrival rate. The server cannot slow the test down, so you
// can see the ceiling. Complete every TODO, then run:
//   k6 run -e RATE=300 -e THREADS=50 -e DURATION=30s lab3-saturation.js
//
// Set THREADS to the maxThreads you started the server with (restart-main.sh).
// The reference answer is ../solution/lab3-saturation.js. Try each TODO first.
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

// ---- Given: settings -------------------------------------------------------
const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const RATE = parseInt(__ENV.RATE || '300', 10);            // requests per second offered
const DURATION = __ENV.DURATION || '30s';                   // measured window
const DELAY_MS = parseInt(__ENV.DELAY_MS || '200', 10);    // how long each request holds a thread
const THREADS = parseInt(__ENV.THREADS || '200', 10);      // maxThreads the server was started with

export const options = {
  // TODO 1 - Open-model load. Add a scenario named 'saturate' with:
  //   executor: 'constant-arrival-rate'
  //   rate: RATE, timeUnit: '1s', duration: DURATION
  //   preAllocatedVUs: 200, maxVUs: 1000
  // Question: why is this 'open' model better than a fixed number of users
  // for finding a ceiling? (Hint: what happens to the arrival rate when the
  // server slows down, in each model?)
  scenarios: {},

  // TODO 2 - Thresholds:
  //   http_req_failed: ['rate<0.01']
  //   'http_req_duration{scenario:saturate}': ['p(95)<500']
  thresholds: {},

  // TODO 3 - Add 'p(99)' to the summary statistics so the summary shows it.
  //          Keep 'avg', 'med', 'p(95)' and 'max'.
  summaryTrendStats: ['avg', 'med', 'p(95)', 'max'],
};

export default function () {
  // TODO 4 - GET `${BASE_URL}/api/slow?delayMs=${DELAY_MS}`, save it as res,
  //          and check that the status is 200 with check(res, {...}).
  //          Question: what does res.status look like when the server refuses
  //          the connection? Write down what you expect before you run it.
}

// TODO 5 - Return the theoretical ceiling in requests per second:
//          threads divided by the time each thread is held (seconds).
//          Hint: THREADS / (DELAY_MS / 1000)
export function expectedCeiling() {
  return 0;
}
