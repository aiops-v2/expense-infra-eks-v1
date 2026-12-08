// k6 load test for the expense app behind the ALB.
//
//   k6 run -e BASE_URL=https://expense.<domain> -e PROFILE=smoke loadtest/expense-load.mjs
//
// PROFILE: smoke | steady | spike | mixed   (default smoke)
//
// Each virtual user signs up once (its own account: the auth cookie is
// Secure + HttpOnly, k6 keeps it per VU), then lists and creates expenses.
// Routes and payload confirmed in expense-backend-v1:
//   POST /api/auth/signup  {email, password, displayName}         -> 201 + cookie
//   GET  /api/categories                                           -> {items: [{id, ...}]}
//   GET  /api/expenses?page=1&limit=25
//   POST /api/expenses     {amount, categoryId, expenseDate, description} -> 201
import http from 'k6/http';
import { check, sleep, fail } from 'k6';
import exec from 'k6/execution';

const BASE_URL = (__ENV.BASE_URL || 'https://expense.example.com').replace(/\/$/, '');
const PROFILE = __ENV.PROFILE || 'smoke';

const profiles = {
  smoke: { executor: 'constant-vus', vus: 1, duration: '1m' },
  steady: { executor: 'constant-vus', vus: 20, duration: '10m' },
  spike: {
    executor: 'ramping-vus',
    startVUs: 0,
    stages: [
      { duration: '1m', target: 100 },
      { duration: '3m', target: 100 },
      { duration: '1m', target: 0 },
    ],
  },
  // ~10 % invalid payloads: 400s next to 2xx, so panels show 4xx is not 5xx.
  mixed: { executor: 'constant-vus', vus: 30, duration: '10m' },
};

if (!profiles[PROFILE]) {
  throw new Error(`unknown PROFILE "${PROFILE}"; use one of ${Object.keys(profiles).join(', ')}`);
}

export const options = {
  scenarios: { [PROFILE]: profiles[PROFILE] },
  thresholds: {
    // Only "expected" responses count, so the deliberate 400s of `mixed` don't fail the run.
    'http_req_failed{expected_response:true}': ['rate<0.01'],
    http_req_duration: ['p(99)<500'],
  },
};

const JSON_HEADERS = { headers: { 'Content-Type': 'application/json' } };
const INVALID_SHARE = PROFILE === 'mixed' ? 0.1 : 0;

// Per-VU state (module scope is per VU in k6).
let categoryIds = null;

function signUp() {
  const id = `${exec.vu.idInTest}-${Date.now()}-${Math.floor(Math.random() * 1e6)}`;
  const res = http.post(
    `${BASE_URL}/api/auth/signup`,
    JSON.stringify({ email: `k6-${id}@lab.local`, password: 'LoadTest#2026', displayName: `k6 ${exec.vu.idInTest}` }),
    { ...JSON_HEADERS, tags: { name: 'POST /api/auth/signup' } },
  );
  if (!check(res, { 'signup 201': (r) => r.status === 201 })) {
    fail(`signup failed: ${res.status} ${res.body}`);
  }

  const cats = http.get(`${BASE_URL}/api/categories`, { tags: { name: 'GET /api/categories' } });
  check(cats, { 'categories 200': (r) => r.status === 200 });
  categoryIds = (cats.json('items') || []).map((c) => c.id);
  if (categoryIds.length === 0) fail('no categories returned (were the migrations applied?)');
}

function today() {
  return new Date().toISOString().slice(0, 10);
}

function randomExpense() {
  return {
    amount: Math.round((10 + Math.random() * 4990) * 100) / 100,
    categoryId: categoryIds[Math.floor(Math.random() * categoryIds.length)],
    expenseDate: today(),
    description: `k6 ${PROFILE} load`,
  };
}

export default function () {
  if (categoryIds === null) signUp();

  const list = http.get(`${BASE_URL}/api/expenses?page=1&limit=25`, { tags: { name: 'GET /api/expenses' } });
  check(list, { 'list 200': (r) => r.status === 200 });

  if (Math.random() < INVALID_SHARE) {
    // Invalid on purpose: negative amount and a bad date -> 400.
    const bad = http.post(
      `${BASE_URL}/api/expenses`,
      JSON.stringify({ ...randomExpense(), amount: -5, expenseDate: '2026-13-45' }),
      {
        ...JSON_HEADERS,
        tags: { name: 'POST /api/expenses (invalid)' },
        responseCallback: http.expectedStatuses(400),
      },
    );
    check(bad, { 'invalid payload 400': (r) => r.status === 400 });
  } else {
    const created = http.post(`${BASE_URL}/api/expenses`, JSON.stringify(randomExpense()), {
      ...JSON_HEADERS,
      tags: { name: 'POST /api/expenses' },
    });
    check(created, { 'create 201': (r) => r.status === 201 });
  }

  sleep(0.5 + Math.random());
}
