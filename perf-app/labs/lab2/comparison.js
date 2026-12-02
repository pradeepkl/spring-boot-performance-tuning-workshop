// =============================================================================
// LAB 2 - control run for the comparison (given, not a TODO)
//
// The Lab 1 endpoint, GET /api/orders/{id}, at the SAME load as the Lab 2
// scenarios (50 users, constant, for DURATION). It shows what the baseline
// endpoint does under Lab 2's load, so thread_wait and io_bound are compared
// with the same load, not only with Lab 1's 20-user baseline.
//
// Run by labs/lab2/run-scenarios.sh. You do not need to edit this file.
// =============================================================================
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';
const VUS = parseInt(__ENV.VUS || '50', 10);
const DURATION = __ENV.DURATION || '30s';
const MAX_ORDER_ID = parseInt(__ENV.MAX_ORDER_ID || '10000', 10);

export const options = {
  scenarios: {
    orders_control: {
      executor: 'constant-vus',
      exec: 'ordersControl',
      vus: VUS,
      duration: DURATION,
    },
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
};

export function ordersControl() {
  const id = Math.floor(Math.random() * MAX_ORDER_ID) + 1;
  const res = http.get(`${BASE_URL}/api/orders/${id}`);
  check(res, { 'orders control: status 200': (r) => r.status === 200 });
}

export default function () {}
