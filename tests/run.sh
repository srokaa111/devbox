#!/usr/bin/env bash
# Real Docker integration tests. Never use a caller's workspace or variable files.
set -euo pipefail
umask 077
cd "$(dirname "${BASH_SOURCE[0]}")/.."
[[ $# == 0 || ( $# == 1 && $1 == --fail-after-create ) ]] ||
  { echo "Usage: ./tests/run.sh [--fail-after-create]" >&2; exit 2; }

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }
equal() { [[ $1 == "$2" ]] || fail "$3 (expected '$2', got '$1')"; }

for tool in terraform docker curl openssl; do
  command -v "$tool" >/dev/null || fail "Missing $tool"
done
docker info >/dev/null
unset TF_WORKSPACE TF_DATA_DIR
export TF_CLI_ARGS=-no-color TF_IN_AUTOMATION=1

# Test names are generated internally. Only this copy has their Terraform state.
root=$PWD
mkdir -p .devbox
sandbox=$(mktemp -d "$root/.devbox/tests.XXXXXXXX")
tag="it$(openssl rand -hex 5)"
a="${tag}a"
b="${tag}b"
port=$((30000 + RANDOM % 16000))
url="http://127.0.0.1:$port"
echo "Testing $a and $b on ports $port and $((port + 1))"

# Check the daemon as well as Terraform. Shared base image caches are intentional.
gone() {
  local prefix="devbox-$1-" resources
  resources=$(docker ps -a --format '{{.Names}}' &&
    docker network ls --format '{{.Name}}' &&
    docker volume ls --format '{{.Name}}' &&
    docker image ls --format '{{.Repository}}:{{.Tag}}') || return 1
  [[ $resources != *"$prefix"* ]]
}

cleanup() {
  local rc=$? env failed=0
  trap - EXIT INT TERM
  cd "$sandbox" || exit 1
  for env in "$a" "$b"; do
    if [[ -s terraform/terraform.tfstate.d/$env/terraform.tfstate ]]; then
      # Bypass the CLI lock if a test was interrupted mid-command.
      TF_WORKSPACE=$env terraform -chdir=terraform destroy -input=false -auto-approve \
        -var-file="environments/$env.tfvars" > "cleanup-$env.log" || failed=1
    fi
    gone "$env" || failed=1
  done
  if (( failed )); then
    echo "Cleanup incomplete. Review Docker and recover using $sandbox" >&2
    exit 1
  fi
  cd "$root"
  [[ $sandbox == "$root"/.devbox/tests.???????? ]] || exit 1
  rm -rf -- "$sandbox"
  pass "Teardown verified for both environments"
  exit "$rc"
}

gone "$a" && gone "$b" || fail "Docker name collision or unavailable engine"
trap cleanup EXIT
trap 'exit 130' INT TERM
mkdir -p "$sandbox/terraform/environments"
cp -R app devbox "$sandbox/"
cp -R terraform/{*.tf,*.sh,.terraform.lock.hcl,modules} "$sandbox/terraform/"
cd "$sandbox"
chmod +x devbox

# Keep detailed Terraform output for diagnostics, without flooding successful runs.
change() {
  ./devbox "$@" > action.log <<< yes || { tail -n 20 action.log; fail "$*"; }
}

provision() {
  local env=$1
  printf 'app_count = %s\napp_start_port = %s\ndb_password = ""\n' "$2" "$3" \
    > "terraform/environments/$env.tfvars.example"
  change create "$env"
  wait_ready "$env"
}

wait_ready() {
  local end=$((SECONDS + 90))
  until ./devbox status "$1" > status.log; do
    if (( SECONDS >= end )); then cat status.log; fail "$1 did not become healthy"; fi
    sleep 2
  done
  tail -n 1 status.log
}

# Use Terraform's exit codes: 0 = unchanged, 1 = error, 2 = changes.
plan_is() {
  local rc=0
  TF_CLI_ARGS_plan=-detailed-exitcode ./devbox plan "$1" > plan.log || rc=$?
  if (( rc != $2 )); then tail -n 20 plan.log; fail "Plan for $1 returned $rc, expected $2"; fi
}

sql() {
  docker exec "devbox-$1-db" psql -X -U devbox -d devbox -v ON_ERROR_STOP=1 -Atc "$2"
}

container_id() { docker inspect --format '{{.Id}}' "$1"; }
http() { curl --noproxy '*' -fsS --max-time 5 "$1"; }

check_routes() {
  local replicas=$1 body seen=' ' i
  equal "$(http "$url/health")" '{"status":"ok"}' "Proxy health endpoint"
  for ((i=0; i<replicas*3; i++)); do
    body=$(http "$url/")
    [[ $body == *"\"environment\":\"$a\""* ]] || fail "Unexpected response: $body"
    [[ $body =~ \"hostname\":\"devbox-${a}-app-([0-9]+)\" ]] || fail "Unexpected hostname: $body"
    (( BASH_REMATCH[1] >= 1 && BASH_REMATCH[1] <= replicas )) || fail "Unexpected replica: $body"
    seen+="${BASH_REMATCH[1]} "
  done
  for ((i=1; i<=replicas; i++)); do
    [[ $seen == *" $i "* ]] || fail "Replica $i received no traffic"
  done
  pass "Replica sequence on port $port:$seen"
}

provision "$a" 2 "$port"
pass "Provisioning and readiness"
if [[ ${1:-} == --fail-after-create ]]; then fail "Intentional cleanup test"; fi
plan_is "$a" 0
pass "Unchanged Terraform plan"
check_routes 2

provision "$b" 1 "$((port + 1))"
app="devbox-$a-app-1"
db="devbox-$a-db"
other_app=$(container_id "devbox-$b-app-1")
other_db=$(container_id "devbox-$b-db")
equal "$(docker port "$app")" "" "App should have no host port"
equal "$(docker port "$db")" "" "DB should have no host port"
for env in "$a" "$b"; do
  equal "$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.NetworkID}}{{end}}' "devbox-$env-app-1")" \
    "$(docker network inspect -f '{{.Id}}' "devbox-$env-network")" "Network membership"
  equal "$(docker inspect -f '{{range .Mounts}}{{.Name}}{{end}}' "devbox-$env-db")" \
    "devbox-$env-postgres-data" "Database volume"
done
sql "$a" 'CREATE TABLE probe (n integer); INSERT INTO probe VALUES (42);' >/dev/null
equal "$(sql "$b" "SELECT to_regclass('public.probe') IS NULL")" t "Database isolation"
pass "Private ports, independent networks and database storage"

change scale "$a" 3
wait_ready "$a"
check_routes 3
plan_is "$a" 0
change scale "$a" 2
wait_ready "$a"
check_routes 2
plan_is "$a" 0
pass "Persistent scale up and down"

old=$(container_id "$app")
restarts=$(docker inspect -f '{{.RestartCount}}' "$app")
docker exec "$app" sh -c 'kill -9 $(pidof node)' || true
end=$((SECONDS + 45))
until (( $(docker inspect -f '{{.RestartCount}}' "$app") > restarts )); do
  (( SECONDS < end )) || fail "No automatic restart"
  sleep 1
done
wait_ready "$a"
equal "$(container_id "$app")" "$old" "Restart must preserve container ID"
pass "Docker recovered the crashed process"

docker rm -f "$app" >/dev/null
if ./devbox status "$a" > status.log; then fail "Missing replica reported healthy"; fi
grep -F "$app  missing" status.log || fail "CLI did not identify missing replica"
plan_is "$a" 2
change create "$a"
wait_ready "$a"
[[ $(container_id "$app") != "$old" ]] || fail "Replica was not replaced"
check_routes 2
pass "Detected and repaired drift"

old=$(container_id "$db")
docker rm -f "$db" >/dev/null
change create "$a"
wait_ready "$a"
[[ $(container_id "$db") != "$old" ]] || fail "Database was not replaced"
equal "$(sql "$a" 'SELECT n FROM probe')" 42 "Persistent row"
pass "Database row survived container replacement"

change destroy "$a"
gone "$a" || fail "Resources remain after destroy"
equal "$(container_id "devbox-$b-app-1")" "$other_app" "Other app changed"
equal "$(container_id "devbox-$b-db")" "$other_db" "Other database changed"
equal "$(http "http://127.0.0.1:$((port+1))/health")" '{"status":"ok"}' "Other endpoint"
plan_is "$b" 0
pass "Destroying $a left $b intact"
