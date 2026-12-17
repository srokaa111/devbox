#!/usr/bin/env bash
# Sourced by devbox from the Terraform root.

prepare_config() {
  [[ ! -L $config ]] || fail "Refusing a symlinked configuration: $config"
  [[ ! -f $config ]] || return 0
  if [[ $command_name != create || ! -f $config.example ]]; then
    fail "Missing terraform/$config. Copy an example, choose free ports and set db_password." 2
  fi
  [[ ! -s terraform.tfstate.d/$name/terraform.tfstate ]] ||
    fail "State already exists for $name. Recover the original configuration before continuing."
  # Keep the generated password out of command arguments and terminal output.
  local password line
  password=$(openssl rand -hex 32) || fail "Install OpenSSL or prepare terraform/$config manually."
  while IFS= read -r line || [[ -n $line ]]; do
    if [[ $line =~ ^db_password[[:space:]]*=[[:space:]]*\"\"[[:space:]]*$ ]]; then
      printf 'db_password = "%s"\n' "$password"
    else
      printf '%s\n' "$line"
    fi
  done < "$config.example" > "$work/new.tfvars"
  mv "$work/new.tfvars" "$config"
  echo "Created terraform/$config with a local password. Keep this file private."
}

prepare_scale() {
  # Only rewrite an unambiguous numeric assignment in the example file format.
  cp "$config" "$work/original.tfvars"
  awk -v n="$replicas" '
    /^[[:space:]]*app_count[[:space:]]*=[[:space:]]*[0-9]+[[:space:]]*((#|\/\/).*)?$/ {
      sub(/[0-9]+/, n)
      matches++
    }
    { print }
    END { if (matches != 1) exit 1 }
  ' "$work/original.tfvars" > "$work/scale.tfvars" ||
    fail "Expected one numeric app_count assignment in $config. Edit it manually and run create."
  input_file="$work/scale.tfvars"
}

check_ports() {
  local ports first count bindings container published binding port
  # Let Terraform evaluate HCL. Check published Docker ports before creating resources.
  ports=$(terraform console "${inputs[@]}" <<< 'format("%d %d", var.app_start_port, var.app_count)')
  read -r first count <<< "${ports//\"/}"
  if [[ ! $first =~ ^[0-9]+$ || ! $count =~ ^[0-9]+$ ]]; then
    echo "Expected a positive whole number for each port and replica count." >&2
    exit 2
  fi
  if [[ $command_name == scale && $count != "$replicas" ]]; then
    fail "The candidate configuration did not set app_count to $replicas."
  fi
  bindings=$(docker ps --format '{{.Names}} {{.Ports}}')
  while read -r container published; do
    [[ $container =~ ^devbox-${name}-(app-[0-9]+|proxy)$ ]] && continue
    for binding in $published; do
      if [[ $binding =~ ^(127\.0\.0\.1|0\.0\.0\.0):([0-9]+)-\>[0-9]+/tcp ]]; then
        port=${BASH_REMATCH[2]}
        if (( port == first )); then
          echo "Port $port is already published by $container. Change app_start_port in $config." >&2
          exit 1
        fi
      fi
    done
  done <<< "$bindings"
}

apply_changes() {
  local result=0 answer
  local options=()
  if [[ $command_name == destroy ]]; then
    options+=(-destroy)
    echo "WARNING: destroying $name also deletes its PostgreSQL volume and data." >&2
  fi
  terraform plan -input=false -detailed-exitcode -out="$work/plan" "${options[@]}" "${inputs[@]}" || result=$?
  case $result in
    0) ;;
    2)
      printf "Type 'yes' to %s %s: " "$command_name" "$name" >&2
      if ! read -r answer || [[ $answer != yes ]]; then
        fail "Cancelled. No changes applied." 3
      fi ;;
    *) fail "Planning failed. No changes applied." ;;
  esac

  # Persist the desired count even when the running count already matches.
  if [[ $command_name == scale ]]; then
    cmp -s "$config" "$work/original.tfvars" || fail "Configuration changed during planning. Retry scale."
    mv "$input_file" "$config"
  fi
  if (( result == 2 )); then
    terraform apply -input=false "$work/plan" ||
      fail "Apply failed. Some resources may have changed. Desired settings retained. Run ./devbox plan $name and retry."
  fi
}

manage_environment() {
  # Serialize initialization and configuration edits across this checkout.
  work=../.devbox/operation
  mkdir -p ../.devbox
  mkdir "$work" 2>/dev/null || fail "Another operation is running. If interrupted, check .devbox/operation before retrying."
  trap 'rm -f "$work/plan" "$work/original.tfvars" "$work/new.tfvars" "$work/scale.tfvars"; rmdir "$work"' EXIT
  trap 'exit 130' INT TERM
  prepare_config
  unset TF_DATA_DIR
  echo "DevBox environment: $name" >&2
  TF_WORKSPACE=default terraform init -input=false -lockfile=readonly >/dev/null
  export TF_WORKSPACE="$name"
  if [[ $command_name == output ]]; then
    terraform output
    return
  fi
  if [[ $command_name == scale || $command_name == destroy ]]; then
    local managed
    managed=$(terraform state list) || fail "Cannot read state for $name."
    [[ -n $managed ]] || fail "No managed resources for $name. Run ./devbox create $name first."
  fi
  input_file=$config
  if [[ $command_name == scale ]]; then
    prepare_scale
  fi
  inputs=(-var=db_password= -var-file="$input_file")
  if [[ $command_name != destroy ]]; then
    check_ports
  fi
  if [[ $command_name == plan ]]; then
    terraform plan -input=false "${inputs[@]}"
  else
    apply_changes
  fi
}
