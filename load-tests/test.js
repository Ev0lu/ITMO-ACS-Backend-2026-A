import http from "k6/http";
import exec from "k6/execution";
import { check, fail } from "k6";

const api = (__ENV.BASE_URL || "http://localhost:3000") + "/api/v1";
const json = { "Content-Type": "application/json" };
const profiles = {
  smoke: { executor: "constant-arrival-rate", rate: 5, duration: "10s" },
  load: { executor: "constant-arrival-rate", rate: Number(__ENV.RATE || 50), duration: "90s" },
  spike: {
    executor: "ramping-arrival-rate",
    startRate: 10,
    stages: [
      { target: 10, duration: "20s" },
      { target: 100, duration: "5s" },
      { target: 100, duration: "30s" },
      { target: 10, duration: "5s" },
      { target: 10, duration: "30s" },
    ],
  },
};

const profile = profiles[__ENV.PROFILE || "smoke"];
if (!profile) throw new Error("Выберите smoke, load или spike");

export const options = {
  scenarios: {
    traffic: { ...profile, timeUnit: "1s", preAllocatedVUs: Number(__ENV.VUS || 20), maxVUs: 80 },
  },
  summaryTrendStats: ["avg", "p(95)", "p(99)"],
  thresholds: {
    dropped_iterations: ["count==0"],
    checks: ["rate>0.99"],
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(95)<500", "p(99)<1000"],
    "http_req_duration{op:search}": ["p(95)<300", "p(99)<600"],
    "http_req_duration{op:profile}": ["p(95)<400", "p(99)<800"],
    "http_req_duration{op:login}": ["p(95)<500", "p(99)<1000"],
    "http_req_failed{op:search}": ["rate<0.01"],
    "http_req_failed{op:profile}": ["rate<0.01"],
    "http_req_failed{op:login}": ["rate<0.01"],
  },
};

export function setup() {
  const email = 'load-' + Date.now() + '@example.com';
  const password = 'Test-' + Math.random().toString(36).slice(2);
  const user = { email, password, full_name: "Тест нагрузки", role: "candidate" };
  const response = http.post(api + "/auth/register", JSON.stringify(user), { headers: json });
  if (response.status !== 201) fail("Регистрация: HTTP " + response.status);
  return { token: response.json("access_token"), credentials: JSON.stringify({ email, password }) };
}

export default function (data) {
  // На 10 итераций приходится 8 поисков, 1 запись профиля и 1 вход.
  const index = exec.scenario.iterationInTest % 10;
  let response;
  if (index < 8) {
    response = http.get(api + "/vacancies?limit=10", { tags: { op: "search" } });
  } else if (index === 8) {
    response = http.put(api + "/me/profile", JSON.stringify({ city: "Казань" }), {
      headers: { ...json, Authorization: "Bearer " + data.token },
      tags: { op: "profile" },
    });
  } else {
    response = http.post(api + "/auth/login", data.credentials, {
      headers: json, tags: { op: "login" },
    });
  }
  check(response, { "HTTP 200": (r) => r.status === 200 });
}
