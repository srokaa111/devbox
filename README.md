# DevBox

DevBox uses Terraform to provision a local Docker environment with a configurable number of Node.js containers and a persistent PostgreSQL database. No cloud account is required.

Each HTTP request returns the hostname of the container that answered. You can see which replica is running on each port and watch Terraform add a third replica without disturbing the first two. The database runs independently, so you can test persistence without adding database code to the server.

## Quick start

Install Git, Terraform **1.9 or later**, and Docker Engine with Linux containers. On Windows, start Docker Desktop. The first run needs internet access to download the Docker provider and any missing images. Node.js and PostgreSQL run inside Docker.

The quick start uses PowerShell and the default Terraform workspace. To run multiple deployments, follow [Named environments](#named-environments) instead.

### 1. Get the project

```powershell
git clone https://github.com/srokaa111/devbox.git
cd devbox/terraform
docker version
terraform version
```

Check that `docker version` shows both a client and a server. Run the remaining commands from `terraform/`.

### 2. Configure a new environment

If you already have `terraform.tfvars`, keep it and skip the copy.

```powershell
Copy-Item terraform.tfvars.example terraform.tfvars
```

Open `terraform.tfvars` and set `db_password` to a unique local password. The blank value in the [example](terraform/terraform.tfvars.example) intentionally fails validation.

| Input | Default | Purpose |
| --- | --- | --- |
| `app_count` | `2` | Number of application containers, at least one |
| `app_start_port` | `3001` | First localhost port. Each replica uses the next port, up to 65535 |
| `db_password` | Required | Initial password for the PostgreSQL administrator `devbox` |

Keep `terraform.tfvars`, state files and their backups private. Terraform redacts the password in normal CLI output, but local state and Docker container settings can contain it. Git ignores the local values and state files.

### 3. Provision DevBox

```powershell
terraform init
terraform validate
terraform plan
terraform apply
```

A fresh setup with the defaults adds **seven resources**. Review the plan and enter `yes` to apply. Terraform prints the app count, URLs and internal database connection details.

### 4. Verify the environment

```powershell
terraform output app_urls
Invoke-RestMethod http://127.0.0.1:3001
Invoke-RestMethod http://127.0.0.1:3002
```

With the default ports, expect these responses.

```text
Hello from devbox-app-1
Hello from devbox-app-2
```

PostgreSQL may take a few seconds to initialize. Once `pg_isready` reports that it accepts connections, run the query.

```powershell
docker exec devbox-db pg_isready -U devbox -d devbox
docker exec devbox-db psql -U devbox -d devbox -c 'SELECT current_database(), current_user;'
```

Both columns should return `devbox`. Run `terraform plan` again to confirm there are no pending changes.

## Named environments

Run `./devbox` from the **repository root** in Bash (Git Bash on Windows). Terraform and the Docker CLI must target the same local Docker engine. Use OpenSSL to generate passwords automatically, or prepare the local files yourself.

| Environment | Replicas | Localhost ports |
| --- | ---: | --- |
| dev | 2 | 8101 |
| test | 1 | 8201 |
| staging | 3 | 8301 |

On first create, DevBox copies the matching example to `terraform/environments/NAME.tfvars` and generates a random password. Existing local files are preserved. For a custom environment, copy an example to the matching filename, set a unique password and choose free ports. Keep all three settings in the file because Terraform also reads the standalone `terraform.tfvars` if present.

```bash
./devbox create dev
./devbox status dev
./devbox scale dev 3
./devbox plan dev
```

Replace `dev` with `test`, `staging` or another lowercase name with a matching file. Use 1–32 letters, digits or hyphens, beginning with a letter and ending with a letter or digit. The name `default` is reserved for the original deployment.

The helper sets `TF_WORKSPACE` for one command. Each name selects its own state under `terraform/terraform.tfstate.d/<name>/`, Docker network, containers, image tag and database volume. Keep the state directory local and intact. Workspaces share the same Docker engine and user permissions.

| Command | Purpose |
| --- | --- |
| `./devbox help` | Show commands and arguments |
| `./devbox list` | List configured environments and container counts, including stopped containers |
| `./devbox status dev` | Report expected containers, health, missing replicas and ports |
| `./devbox logs dev` | Print up to 50 recent lines from each container |
| `./devbox output dev` | Read saved Terraform outputs |
| `./devbox plan dev` | Preview changes without applying them |
| `./devbox create dev` | Provision or reconcile the environment |
| `./devbox scale dev 3` | Persist three replicas and apply the reviewed plan |
| `./devbox destroy dev` | Remove the environment and its database volume |

Review the **whole plan** before typing `yes`. Scaling also applies other pending changes. DevBox updates the numeric `app_count` in your local file after approval. Cancellation or a failed plan leaves the count unchanged. If apply fails, the new count remains the target. Fix the issue, run `./devbox plan dev`, then retry with `./devbox create dev`. To reverse the change, scale to the previous count.

Reserve one free localhost port per named environment. The helper checks common Docker port bindings, but other host processes can still occupy ports. Exit codes are 0 for success, 2 for usage errors and 3 for cancelled changes. Other failures return a nonzero status. Interrupted runs can leave a private directory under `.devbox/operation`. Only remove it after confirming that no operation is running. It may contain passwords and a saved plan.

**Destroying an environment deletes its database volume.** Run `./devbox destroy test` to remove only test after reviewing the plan. The configuration remains available for recreation. Use the CLI for named environments throughout. The standalone commands below still run from `terraform/` in the default workspace.

### Round-robin routing

Named environments expose only Nginx on `app_start_port`. For dev, requests go from `127.0.0.1:8101` through Nginx to the application containers on port 3000. PostgreSQL stays internal.

```bash
./devbox plan dev
./devbox create dev
for i in {1..6}; do curl -fsS http://127.0.0.1:8101; done
```

Compare the returned hostnames. Each response includes the environment name and Node.js process uptime in seconds. Use `./devbox output dev` for the URL if you changed the port.

When upgrading an older environment, the first apply rebuilds the app image and replaces the directly published app containers. Their extra host ports disappear. The [proxy module](terraform/modules/proxy) renders the upstream list from Docker container names. Scaling replaces Nginx to load the updated configuration, so the endpoint can briefly be unavailable.

### Health and recovery

Run `./devbox status dev` after provisioning. Allow a few seconds for the first checks. A two-replica deployment has four expected containers. Status uses the last applied Terraform replica count and live Docker status. It exits 0 when all expected containers are healthy and 1 if any are starting, stopped, unhealthy or missing. Older deployments need a reviewed `./devbox create dev` before they have these checks.

| Check | What a successful check means |
| --- | --- |
| Node.js | The replica's HTTP server answers `GET /health` with HTTP 200. It has no database dependency. |
| Nginx | A request through the proxy reaches a responsive replica. Check individual replicas too. |
| PostgreSQL | `pg_isready` reports that the server accepts TCP connections. This does not verify credentials or application queries. |

Docker runs the checks every five seconds with a three-second timeout and three retries. PostgreSQL gets a 15-second startup grace period. A health check records a result. It cannot restart a process or remove a backend from Nginx. The `unless-stopped` policy restarts a container after its main process exits unexpectedly and respects manual stops. Deleting a container removes that policy along with it.

To see the difference, use a **disposable** named environment with two replicas. The following example assumes a new `lab.tfvars` copied from the dev example, with a unique password and a free port. Wait for healthy status before each experiment.

```bash
./devbox create lab
./devbox status lab
app=devbox-lab-app-1

# Terminate Node inside the test container. Docker restarts the same container.
docker exec "$app" sh -c 'kill -9 $(pidof node)'
docker inspect --format '{{.Id}} restarts={{.RestartCount}}' "$app"

# Suspend Node, wait about 30 seconds, then resume it.
docker exec "$app" sh -c 'kill -STOP $(pidof node)'
sleep 30
./devbox status lab || echo "Check the unhealthy replica above"
docker exec "$app" sh -c 'kill -CONT $(pidof node)'

# Remove only this disposable replica. Terraform detects drift when invoked.
docker rm -f "$app"
./devbox plan lab
./devbox create lab
./devbox status lab
```

Terraform does not continuously monitor Docker. The plan previews a replacement for the missing replica. Approving `create` restores it with a new container ID. When finished, `./devbox destroy lab` removes the disposable environment, including its database volume.

## How standalone mode works

```text
Host                        Docker bridge: devbox-network

127.0.0.1:3001  ─────────►  devbox-app-1:3000  ┐
                                               ├─ shared Node.js 24 Alpine image
127.0.0.1:3002  ─────────►  devbox-app-2:3000  ┘

                            devbox-db:5432  ─────►  devbox-postgres-data
                            PostgreSQL 16 Alpine    named volume
```

- **Networking.** Each app listens on port 3000 inside its container. Docker publishes a different loopback port for each instance. Containers on the bridge can reach `devbox-db:5432`. The database has no published host port.
- **Image builds.** Terraform hashes [server.js](app/server.js), the [Dockerfile](app/Dockerfile) and [.dockerignore](app/.dockerignore). Editing one triggers a rebuild on the next apply. Include any new source files in both the Docker build and the image triggers.
- **Storage.** PostgreSQL writes to `/var/lib/postgresql/data` on a named volume. Replacing the container preserves the data while the volume exists. Changing `db_password` alone won't rotate the password of an initialized database.

## Scale the standalone app

Set `app_count = 3` in `terraform.tfvars`, then review and apply the change.

```powershell
terraform plan
terraform apply
terraform output app_urls
```

Starting from the defaults, the plan adds one container. The third instance responds at [127.0.0.1:3003](http://127.0.0.1:3003). Set the count back to `2` and apply again to remove it. The database and volume stay in place.

## Terraform files

| File | Purpose |
| --- | --- |
| [versions.tf](terraform/versions.tf) | Declares the Terraform version and Docker provider constraint |
| [.terraform.lock.hcl](terraform/.terraform.lock.hcl) | Records the selected provider version and checksums |
| [main.tf](terraform/main.tf) | Connects the network, application and PostgreSQL modules |
| [modules/network](terraform/modules/network) | Creates the shared bridge network |
| [modules/application](terraform/modules/application) | Builds the app image and runs replicas on the bridge network |
| [modules/postgres](terraform/modules/postgres) | Manages the database image, container and persistent volume |
| [moved.tf](terraform/moved.tf) | Maps original resource addresses to their locations inside the modules |
| [variables.tf](terraform/variables.tf) | Defines defaults and validates inputs |
| [outputs.tf](terraform/outputs.tf) | Builds the URL map and reports database connection details |

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Docker connection fails | Start Docker Desktop or Docker Engine and verify the server appears in `docker version`. |
| Port already allocated | Pick a free consecutive range with `app_start_port`, then review the plan before applying. |
| Container name already in use | Check `docker ps -a` and `terraform state list`. Use the original working directory and state if DevBox already exists. |
| Database is still starting | Check `docker logs devbox-db` and retry `pg_isready`. |

## Clean up

**Back up any database data you want to keep.** Destroying DevBox removes its containers, network and database volume, including all PostgreSQL records.

```powershell
terraform destroy
```

Review the destruction plan before confirming. The PostgreSQL image stays cached for reuse. Your local `terraform.tfvars` also remains available for the next setup.
