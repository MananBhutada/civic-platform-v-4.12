#!/usr/bin/env bash
set -euo pipefail

API_URL="${API_URL:-http://localhost:5000/api}"
RUN_ID="${GITHUB_RUN_ID:-$(date +%s)}"
EMAIL="mvp-smoke-${RUN_ID}@example.test"
PASSWORD="SmokePass-${RUN_ID}!"
NAME="Nagar Register CI Smoke"

post_json() {
  local url="$1"
  local payload="$2"
  curl --fail --silent --show-error -H "Content-Type: application/json" -d "$payload" "$url"
}

read_otp() {
  local otp_type="$1"
  docker compose exec -T postgres psql -U postgres -d civic_platform \
    -v email="$EMAIL" -v otp_type="$otp_type" -tA \
    -c "SELECT otp_code FROM otp_verifications WHERE email = :'email' AND type = :'otp_type' AND used = FALSE ORDER BY created_at DESC LIMIT 1;" \
    | tr -d '[:space:]'
}

echo "==> Workflow A: register and verify email OTP"
REGISTER_PAYLOAD=$(jq -n --arg name "$NAME" --arg email "$EMAIL" --arg password "$PASSWORD" '{name:$name,email:$email,password:$password}')
post_json "$API_URL/auth/register" "$REGISTER_PAYLOAD" >/dev/null
REGISTER_OTP="$(read_otp register)"
test -n "$REGISTER_OTP"
VERIFY_PAYLOAD=$(jq -n --arg email "$EMAIL" --arg otp "$REGISTER_OTP" '{email:$email,otp:$otp}')
VERIFY_RESPONSE=$(post_json "$API_URL/auth/verify-otp" "$VERIFY_PAYLOAD")
echo "$VERIFY_RESPONSE" | jq -e '.token and .user.role == "citizen"' >/dev/null

echo "==> Workflow A: login and verify login OTP"
LOGIN_PAYLOAD=$(jq -n --arg email "$EMAIL" --arg password "$PASSWORD" '{email:$email,password:$password}')
post_json "$API_URL/auth/login" "$LOGIN_PAYLOAD" >/dev/null
LOGIN_OTP="$(read_otp login)"
test -n "$LOGIN_OTP"
LOGIN_VERIFY_PAYLOAD=$(jq -n --arg email "$EMAIL" --arg otp "$LOGIN_OTP" '{email:$email,otp:$otp}')
LOGIN_RESPONSE=$(post_json "$API_URL/auth/verify-login-otp" "$LOGIN_VERIFY_PAYLOAD")
TOKEN="$(echo "$LOGIN_RESPONSE" | jq -er '.token')"
curl --fail --silent --show-error -H "Authorization: Bearer $TOKEN" "$API_URL/auth/me" | jq -e --arg email "$EMAIL" '.user.email == $email' >/dev/null

echo "==> Workflow D: submit text-only complaint"
LAT="$(awk -v n="$RUN_ID" 'BEGIN { printf "%.6f", 21.1458 + (n % 97) * 0.0003 }')"
LNG="$(awk -v n="$RUN_ID" 'BEGIN { printf "%.6f", 79.0882 + (n % 89) * 0.0003 }')"
TITLE="Pothole smoke test ${RUN_ID}"
DESCRIPTION="Automated text-only pothole complaint for CI run ${RUN_ID}; unique verification content."
COMPLAINT_PAYLOAD=$(jq -n --arg title "$TITLE" --arg description "$DESCRIPTION" --arg lat "$LAT" --arg lng "$LNG" '{title:$title,description:$description,latitude:$lat,longitude:$lng}')
COMPLAINT_RESPONSE=$(curl --fail --silent --show-error -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "$COMPLAINT_PAYLOAD" "$API_URL/complaints")
COMPLAINT_ID="$(echo "$COMPLAINT_RESPONSE" | jq -er '.complaint.id')"

echo "==> Workflow E: promote smoke user to admin, open dashboard and update complaint"
docker compose exec -T postgres psql -U postgres -d civic_platform -v email="$EMAIL" -c "UPDATE users SET role='admin' WHERE email = :'email';" >/dev/null
curl --fail --silent --show-error -H "Authorization: Bearer $TOKEN" "$API_URL/admin/dashboard" | jq -e 'type == "object"' >/dev/null
STATUS_PAYLOAD=$(jq -n --arg remarks "Verified by automated MVP integration smoke test ${RUN_ID}" '{status:"verified",remarks:$remarks}')
curl --fail --silent --show-error -X PUT -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "$STATUS_PAYLOAD" "$API_URL/complaints/$COMPLAINT_ID/status" | jq -e '.complaint.status == "verified"' >/dev/null

echo "==> Workflow E: restore citizen role and verify citizen-side complaint status"
docker compose exec -T postgres psql -U postgres -d civic_platform -v email="$EMAIL" -c "UPDATE users SET role='citizen' WHERE email = :'email';" >/dev/null
curl --fail --silent --show-error -H "Authorization: Bearer $TOKEN" "$API_URL/complaints/$COMPLAINT_ID" | jq -e '.complaint.status == "verified"' >/dev/null

echo "==> Workflow A: logout revokes the JWT"
curl --fail --silent --show-error -X POST -H "Authorization: Bearer $TOKEN" "$API_URL/auth/logout" | jq -e '.message == "Logged out successfully"' >/dev/null
HTTP_STATUS="$(curl --silent --output /dev/null --write-out '%{http_code}' -H "Authorization: Bearer $TOKEN" "$API_URL/auth/me")"
test "$HTTP_STATUS" = "401"

echo "MVP smoke workflows passed: citizen OTP registration/login/logout, text-only complaint, admin dashboard/status update, citizen-side status readback."
