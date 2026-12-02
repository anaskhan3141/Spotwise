// Floods the queue to exercise KEDA's queue-depth scaler (worker 0 -> N -> 0).
// Usage: k6 run -e BASE_URL=http://<api-external-ip> -e BATCHES=50 loadtest/queue-flood.js
// Total jobs = BATCHES * 10 (default 500).
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL;
const BATCHES = parseInt(__ENV.BATCHES || '50');

export const options = {
  scenarios: {
    flood: {
      executor: 'shared-iterations',
      vus: 5,
      iterations: BATCHES,
      maxDuration: '5m',
    },
  },
};

export default function () {
  const res = http.post(`${BASE_URL}/jobs?n=10`);
  check(res, { 'status 200': (r) => r.status === 200 });
}
