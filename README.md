<a id="readme-top"></a>

<div align="center">
  <h1>DevBox</h1>
  <p>Run isolated development environments on one Docker host with Terraform and Bash.</p>
  <p><a href="#getting-started"><strong>Get started »</strong></a></p>
  <p>
    <a href="#usage">Try the demo</a> ·
    <a href="docs/operations.md">Operations guide</a> ·
    <a href="https://github.com/srokaa111/devbox/issues/new?labels=bug">Report a bug</a> ·
    <a href="https://github.com/srokaa111/devbox/issues/new?labels=enhancement">Request a feature</a>
  </p>
</div>

<details>
  <summary>Table of Contents</summary>
  <ol>
    <li><a href="#about-the-project">About The Project</a>
      <ul>
        <li><a href="#built-with">Built With</a></li>
        <li><a href="#architecture">Architecture</a></li>
        <li><a href="#why-terraform">Why Terraform</a></li>
      </ul>
    </li>
    <li><a href="#getting-started">Getting Started</a>
      <ul>
        <li><a href="#prerequisites">Prerequisites</a></li>
        <li><a href="#installation">Installation</a></li>
      </ul>
    </li>
    <li><a href="#usage">Usage</a>
      <ul>
        <li><a href="#cli-reference">CLI reference</a></li>
        <li><a href="#environment-configuration">Environment configuration</a></li>
        <li><a href="#health-and-recovery">Health and recovery</a></li>
        <li><a href="#infrastructure-tests">Infrastructure tests</a></li>
        <li><a href="#security-and-limitations">Security and limitations</a></li>
      </ul>
    </li>
    <li><a href="#roadmap">Roadmap</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#contact">Contact</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>

## About The Project

DevBox lets you run development, testing and staging side by side on a laptop. Each environment gets a local URL, an Nginx reverse proxy, a configurable number of Node.js replicas and its own PostgreSQL data volume. No cloud account is required.

I built DevBox to learn how infrastructure changes behave after the first deployment. You can scale one environment while another serves traffic, delete a container and inspect Terraform's recovery plan, or replace a database container and check that its data survives.

### Built With

| Technology | Role |
| --- | --- |
| [Terraform](https://developer.hashicorp.com/terraform) and the [Docker provider](https://registry.terraform.io/providers/kreuzwerker/docker/latest) | Provision resources and track each environment in a separate local workspace |
| [Docker](https://www.docker.com/) | Run Linux containers with dedicated bridge networks and named volumes |
| [Bash](https://www.gnu.org/software/bash/) | Manage environments and run integration tests |
| [Nginx](https://nginx.org/) | Distribute requests across replicas using round robin |
| [Node.js](https://nodejs.org/) | Report hostname, environment and process uptime through a small HTTP server |
| [PostgreSQL](https://www.postgresql.org/) | Demonstrate persistent storage and database readiness |

### Architecture

```mermaid
flowchart LR
    CLI["./devbox create dev"] --> TF["Terraform"]
    TF --> State[("Local state · dev")]
    TF --> Engine["Docker Engine"]
    Engine -. provisions .-> Net
    Client["localhost:8101"] --> Proxy
    subgraph Net["devbox-dev-network"]
        Proxy["Nginx :80"] --> A["Node.js replica 1 :3000"]
        Proxy --> B["Node.js replica 2 :3000"]
        DB["PostgreSQL :5432"]
    end
    DB --> Volume[("devbox-dev-postgres-data")]
```

The [root configuration](terraform/main.tf) connects four modules. The [network](terraform/modules/network) supplies a private bridge. The [application](terraform/modules/application) supplies container names to the [proxy](terraform/modules/proxy), which renders its [upstream list](terraform/modules/proxy/nginx.conf.tftpl). The [database](terraform/modules/postgres) runs independently. The demo app makes no SQL queries.

### Why Terraform

Docker Compose would be simpler for running a single local stack. Terraform makes the lifecycle of the stack visible. A plan shows which resources will change, a workspace records which objects belong to an environment, and [moved blocks](terraform/moved.tf) preserve resource identities when code moves into modules. DevBox also prefixes Docker names because separate state files alone cannot prevent naming conflicts on a shared engine.

<p align="right"><a href="#readme-top">Back to top</a></p>

## Getting Started

### Prerequisites

- Git and Bash, including Git Bash on Windows
- Terraform 1.9 or later
- A running Docker Engine with Linux containers, or Docker Desktop
- OpenSSL for generated passwords and curl for the demo and tests

Use the same local Docker engine for Terraform and the Docker CLI. The first run downloads the [locked provider](terraform/.terraform.lock.hcl) and any missing images. Node.js, Nginx and PostgreSQL run inside Docker.

### Installation

Clone the repository and run the CLI from its root. The dev example needs localhost port 8101.

```bash
git clone https://github.com/srokaa111/devbox.git
cd devbox
docker version
terraform version
./devbox create dev
```

On first creation, DevBox copies the [dev example](terraform/environments/dev.tfvars.example) to `terraform/environments/dev.tfvars` and generates a database password. Review the plan and type `yes` to apply. Existing local files are preserved.

```bash
./devbox status dev
curl -fsS http://127.0.0.1:8101/health
```

Allow a few seconds for the checks to run. The default dev environment should report `4/4 healthy` and the HTTP endpoint should return `{"status":"ok"}`.

For the original PowerShell setup with direct access to each replica, see [standalone mode](docs/operations.md#standalone-mode).

<p align="right"><a href="#readme-top">Back to top</a></p>

## Usage

Send six requests to the same URL. Compare the hostnames, then add a replica and repeat the loop.

```bash
for i in {1..6}; do curl -fsS http://127.0.0.1:8101/; done
./devbox scale dev 3
./devbox status dev
./devbox plan dev
```

The URL stays the same. Scaling replaces Nginx to load the new upstream list, so requests may briefly fail. Once the environment is healthy, a fresh plan should show no pending changes.

### CLI reference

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

**Destroying an environment deletes its PostgreSQL volume and all records in it.** The local configuration file remains available for recreation.

### Environment configuration

| Example | Replicas | Local URL |
| --- | ---: | --- |
| [dev](terraform/environments/dev.tfvars.example) | 2 | http://127.0.0.1:8101 |
| [test](terraform/environments/test.tfvars.example) | 1 | http://127.0.0.1:8201 |
| [staging](terraform/environments/staging.tfvars.example) | 3 | http://127.0.0.1:8301 |

For a custom environment, copy an example to `terraform/environments/NAME.tfvars`. Set `app_count` to a positive integer, `app_start_port` to a free localhost port and `db_password` to a unique password. Use 1–32 lowercase letters, digits or hyphens. Start with a letter and end with a letter or digit. The name `default` is reserved.

The CLI selects the matching workspace for each command. Scaling writes the approved replica count to the local file. If an apply fails partway through, the desired count remains available for a retry. See the [operations guide](docs/operations.md) for recovery steps and troubleshooting.

### Health and recovery

| Event | What happens |
| --- | --- |
| Node exits unexpectedly | Docker's `unless-stopped` policy restarts the same container. |
| A process stops responding | Docker marks the container unhealthy after repeated failed checks. Health checks alone do not restart it. |
| A replica is deleted | `status` reports it missing. `plan` detects drift when invoked. Approving `create` restores it with a new container ID. |
| PostgreSQL is replaced | The new container mounts the existing volume. Its original credentials still apply. |

Terraform does not continuously monitor Docker. The [recovery walkthrough](docs/operations.md#health-and-recovery) demonstrates each application failure in a disposable environment.

### Infrastructure tests

```bash
./tests/run.sh
```

The [Bash suite](tests/run.sh) creates two disposable environments with separate state, credentials and ports. It checks isolation, idempotency, scaling, routing, process recovery, drift repair and PostgreSQL persistence. Allow several minutes. Exit code 0 means the checks and cleanup passed.

In a local run, six requests reached replicas `1 2 1 2 1 2`. After scaling, nine requests reached `1 2 3 1 2 3 1 2 3`. The suite also read back the value `42` after replacing the database container. The routing assertion checks that every replica responds, without requiring a particular order or exact distribution.

Run `./tests/run.sh --fail-after-create` to test cleanup on failure. Expect a deliberate failure, a teardown check and exit code 1. If cleanup fails, the runner prints the retained sandbox path. Use that copy's CLI and test names to recover. A forced termination can bypass cleanup.

### Security and limitations

- Only Nginx publishes a loopback port in named environments. Workspaces share one Docker host and its permissions. A host failure affects every environment.
- Keep `.tfvars` files, state, saved plans and `.devbox/` private. Terraform can store credentials in state even when terminal output redacts them.
- PostgreSQL uses `db_password` during initialization. Changing the file alone does not rotate an existing database password. Back up important data separately before teardown.

<p align="right"><a href="#readme-top">Back to top</a></p>

## Roadmap

- [x] Provision isolated environments with reusable Terraform modules
- [x] Add persistent scaling, load balancing and health reporting
- [x] Automate failure and recovery tests
- [ ] Verify traffic distribution within a defined tolerance
- [ ] Add PostgreSQL backup and restore commands
- [ ] Run automated checks in GitHub Actions

<p align="right"><a href="#readme-top">Back to top</a></p>

## Contributing

Open an [issue](https://github.com/srokaa111/devbox/issues) to describe a bug or propose a change. For a pull request, fork the repository, create a branch and include the steps you used to verify the change. Run `terraform -chdir=terraform fmt -check -recursive` and `./tests/run.sh` before submitting. Exclude credentials, state and generated files.

## License

This repository does not currently include a license file.

## Contact

[Sróka András](https://github.com/srokaa111) · [DevBox repository](https://github.com/srokaa111/devbox) · [Issues](https://github.com/srokaa111/devbox/issues)

## Acknowledgments

README structure adapted from [Best-README-Template](https://github.com/othneildrew/Best-README-Template) by [Othneil Drew](https://github.com/othneildrew).

<p align="right"><a href="#readme-top">Back to top</a></p>
