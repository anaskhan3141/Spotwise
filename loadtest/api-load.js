// Ramps request rate up and down to exercise KEDA's Prometheus scaler + NAP node scale-up.
// Usage: k6 run -e BASE_URL=http://<api-external-ip> loadtest/api-load.js
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL;

export const options = {
  scenarios: {
    ramp: {
      executor: 'ramping-arrival-rate',
      startRate: 5,
      timeUnit: '1s',
      preAllocatedVUs: 50,
      maxVUs: 300,
      stages: [
        { target: 5, duration: '1m' },    // idle baseline
        { target: 150, duration: '2m' },  // ramp up
        { target: 150, duration: '5m' },  // hold peak
        { target: 5, duration: '2m' },    // ramp down
        { target: 5, duration: '5m' },    // watch scale-in + consolidation
      ],
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.05'],
    http_req_duration: ['p(95)<1000'],
  },
};

export default function () {
  const res = http.get(`${BASE_URL}/cpu?ms=50`);
  check(res, { 'status 200': (r) => r.status === 200 });
}
