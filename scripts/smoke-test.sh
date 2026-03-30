#!/bin/bash
set -euo pipefail

NS="${TF_VAR_namespace:-ems-app}"
PASS=0; FAIL=0
APP=$(minikube service employee-management-svc -n "$NS" --url 2>/dev/null)
MINIKUBE_IP=$(minikube ip)

echo "═══════════════════════════════════════════════"
echo "  EMS SMOKE TESTS"
echo "  App:        ${APP}"
echo "  Grafana:    http://${MINIKUBE_IP}:32000"
echo "  Prometheus: http://${MINIKUBE_IP}:32001"
echo "═══════════════════════════════════════════════"

# Wait for app readiness
for i in {1..12}; do
  S=$(curl -s -o /dev/null -w "%{http_code}" \
    --connect-timeout 5 "${APP}/health" || echo "000")
  [ "$S" = "200" ] && echo "✅ App is ready!" && break
  echo "  ⏳ Attempt ${i}/12 (HTTP ${S})"; sleep 5
done

check() {
  local N="$1" C="$2" E="$3"
  R=$(eval "$C" 2>/dev/null || echo "FAILED")
  if echo "$R" | grep -q "$E"; then
    echo "  ✅ $N"; ((PASS++)) || true
  else
    echo "  ❌ $N (expected: $E)"; ((FAIL++)) || true
  fi
}

# App tests
check "GET /health (OK + DB)"        "curl -s ${APP}/health"                  '"database":"connected"'
check "GET /api/employees (5)"       "curl -s ${APP}/api/employees"           '"total":5'
check "GET /api/employees/stats"     "curl -s ${APP}/api/employees/stats"     '"total_employees"'
check "POST /api/employees 201"      "curl -s -o /dev/null -w '%{http_code}' \
  -X POST ${APP}/api/employees \
  -H 'Content-Type: application/json' \
  -d '{\"first_name\":\"Test\",\"last_name\":\"User\",\"email\":\"test.smoke@company.com\",
       \"department\":\"Engineering\",\"position\":\"Tester\",\"salary\":75000}'" "201"
check "POST validation 400"          "curl -s -o /dev/null -w '%{http_code}' \
  -X POST ${APP}/api/employees \
  -H 'Content-Type: application/json' \
  -d '{\"first_name\":\"X\"}'"       "400"
check "GET /metrics Prometheus"      "curl -s ${APP}/metrics"                 "ems_http_requests_total"

# K8s checks
check "API pods running"             "kubectl get pods -n ${NS} | grep employee" "Running"
check "Postgres pod running"         "kubectl get pods -n ${NS} | grep postgres"  "Running"
check "PVC Bound"                    "kubectl get pvc -n ${NS}"               "Bound"
check "HPA active"                   "kubectl get hpa -n ${NS}"               "employee-management"
check "TF state exists"              "ls terraform/terraform.tfstate"         "tfstate"

# Monitoring checks
check "Grafana health"               "curl -s -u admin:admin123 http://${MINIKUBE_IP}:32000/api/health" '"ok"'
check "Prometheus up"                "curl -s http://${MINIKUBE_IP}:32001/api/v1/targets" '"health":"up"'

echo ""
echo "═══════════════════════════════════════════════"
printf "  Results: %d passed / %d total\n" "$PASS" "$((PASS+FAIL))"
[ "$FAIL" -eq 0 ] \
  && echo "  ✅ ALL SMOKE TESTS PASSED" \
  || echo "  ❌ ${FAIL} FAILED"
echo "═══════════════════════════════════════════════"
[ "$FAIL" -eq 0 ] || exit 1
