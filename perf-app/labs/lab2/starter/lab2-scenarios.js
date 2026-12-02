// =============================================================================
// LAB 2 - Find where the request waits  (participant starter file)
//
// Two scenarios, one file. Choose one with -e SCENARIO=thread_wait or io_bound.
// Complete every TODO, then run:
//   k6 run -e SCENARIO=thread_wait lab2-scenarios.js
//   k6 run -e SCENARIO=io_bound    lab2-scenarios.js
//
// The reference answer is in ../../../load/lab1-scenarios.js. Try each TODO first.
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

// ---- Given: settings -------------------------------------------------------
const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const SCENARIO = __ENV.SCENARIO || 'thread_wait';        // thread_wait | io_bound
const VUS = parseInt(__ENV.VUS || '50', 10);             // concurrent virtual users
const DURATION = __ENV.DURATION || '30s';                 // measured window
const DELAY_MS = parseInt(__ENV.DELAY_MS || '200', 10);  // thread_wait: how long to sleep
const IO_CALLS = parseInt(__ENV.IO_CALLS || '3', 10);    // io_bound: downstream calls per request
const IO_DELAY_MS = parseInt(__ENV.IO_DELAY_MS || '100', 10); // io_bound: delay of each call

export const options = {
  // TODO 1 - Build the scenario for the chosen SCENARIO.
  //   Use the executor 'constant-vus' with vus: VUS and duration: DURATION.
  //   The exec name is 'threadWait' for thread_wait and 'ioBound' for io_bound.
  //   Hint: scenarios: { [SCENARIO]: { executor: ..., exec: ..., vus, duration } }
  //   Use a lookup object, or two if-statements, to choose the exec name.
  scenarios: {},

  // TODO 2 - Add thresholds for the scenario you chose:
  //   'http_req_failed{scenario:<name>}':     ['rate<0.01']
  //   'http_req_duration{scenario:<name>}':   ['p(95)<1000']
  //   Use the same scenario name as the key in TODO 1.
  // Question: what does a threshold on p(95) tell you that the average does not?
  thresholds: {},
};

// Scenario 1: thread_wait. The server sleeps for DELAY_MS.
export function threadWait() {
  // TODO 3 - GET `${BASE_URL}/api/slow?delayMs=${DELAY_MS}` and check that
  //          the status is 200. Save the response in a variable named res.
  //          Then call check(res, { 'thread_wait: status 200': ... }).
  // Question for later: during this scenario, does the server spend CPU time
  // for each request, or does it wait?
}

// Scenario 2: io_bound. The server makes IO_CALLS downstream calls, one after another.
export function ioBound() {
  // TODO 4 - GET `${BASE_URL}/api/io?calls=${IO_CALLS}&delayMs=${IO_DELAY_MS}`.
  //          Save the response as res, and check that the status is 200.
  //
  // TODO 5 - Add a second check: the body field downstreamSleptMs should equal
  //          IO_CALLS * IO_DELAY_MS. Use res.json('downstreamSleptMs').
  //          Name the check 'downstream time matches'.
  // Question: what does this check confirm about the downstream calls?
}

// k6 needs a default export. It is not used once TODO 1 defines the scenario.
export default function () {}
