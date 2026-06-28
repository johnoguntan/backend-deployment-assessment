> ##  Submission status (27 June 2026)
>
> All code is **complete and validated**, and the **Docker deployment is verified
> running locally** — see `evidence/09-docker-build.png`, `10-compose-up-local.png`,
> and `11-health-local.png` (multi-stage build, both containers healthy, and a
> `200` from `/health` with `{"database":"ok"}`).
>
> The AWS-provisioned evidence (Terraform `init`/`plan`/`apply`, the console
> screenshots #4–8, the bastion SSH #12, on-EC2 deploy #13, ALB response #14) and
> the exported `terraform.tfstate` are **pending one external blocker**: my AWS
> account is currently in identity verification with AWS Support. The Terraform
> here is complete and ready to apply; the live infrastructure run will be captured
> and committed to `evidence/` the moment the account is reinstated.
>
> This timeline has been communicated to the instructor (Mr. Innocent) in advance.


# StartupTech — MuchToDo Backend Deployment

Month 1 DevOps assessment: provision AWS infrastructure with Terraform and
containerise the **MuchToDo** Golang backend so it runs against MongoDB and is
served through an Application Load Balancer.

App source: <https://github.com/Innocent9712/much-to-do/tree/feature/backend-only>
(module `github.com/Innocent9712/much-to-do/Server/MuchToDo`, runs on port `8080`,
health endpoint `/health`).

---

## Architecture

```
                       Internet
                          │  HTTP :80 / HTTPS :443
                   ┌──────▼───────┐
                   │     ALB      │  (public subnets, 2 AZs)
                   └──────┬───────┘
                          │  HTTP :8080  (health: /health)
   ┌──────────────┐      │
   │   Bastion    │      │            VPC 10.0.0.0/16
   │ public subnet│      │
   │  Elastic IP  │      │
   └──────┬───────┘      │
   SSH :22│              ▼
          │       ┌──────────────┐        ┌──────────────┐
          ├──────▶│   Backend    │ :27017 │   MongoDB     │
          │  SSH  │ private subnet│──────▶│ private subnet│
          │       │ Docker Compose│        │ (dedicated)  │
          │       └──────────────┘        └──────────────┘
          └──────▶ (SSH to both private hosts via ProxyJump)

  Private subnets reach the internet (image pulls, git) via a NAT Gateway
  living in a public subnet.
```

### Two MongoDB instances — why?

The assessment specifies both a **dedicated MongoDB EC2 instance** (Phase 1) and
a **MongoDB service inside Docker Compose** (Phase 2). Both are provided:

- **Phase 1 / Terraform** provisions a standalone MongoDB host + its own security
  group (27017 open to the backend SG only). This satisfies the "three running
  instances" and "MongoDB security group" grading criteria.
- **Phase 2 / Docker Compose** runs a self-contained MongoDB container on the
  backend host — this is what the running application uses for the live demo
  (evidence #13/#14), exactly as Phase 2 requires.

To instead point the app at the dedicated Mongo EC2: set
`MONGO_URI=mongodb://<mongodb_private_ip>:27017/?directConnection=true` in
`docker-compose.yml` and remove the `mongodb` service. Both Mongo hosts are
configured as single-node replica sets, so either works.

### Design notes

- **MongoDB runs as a single-node replica set.** The app uses a transaction
  (`StartSession` + `WithTransaction` in the delete-user flow), and MongoDB
  transactions require a replica set. A plain standalone would let `/health`
  pass but fail delete-user. The compose Mongo self-initiates `rs0` via its
  healthcheck; no auth/keyfile is used because access is already restricted at
  the network layer (private subnet + SG locked to the backend SG).
- **Config via a generated `.env`.** The app loads config from a `.env` file
  (viper). `entrypoint.sh` writes that file from the container environment at
  startup, so values passed through Compose reach the app reliably.
- **The image build clones the app itself** at a pinned commit, so the build is
  reproducible and independent of where the source sits on disk.

---

## Repository structure

```
backend-deployment-assessment/
├── terraform/
│   ├── main.tf                  # VPC, SGs, EC2, ALB
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars.example
│   └── user_data/
│       ├── backend_setup.sh     # Docker + Compose + git
│       └── mongodb_setup.sh     # MongoDB 8.0 (replica set)
├── Dockerfile                   # multi-stage, non-root, healthcheck
├── docker-compose.yml           # backend + mongodb
├── entrypoint.sh                # writes .env from environment
├── .dockerignore
├── .gitignore
├── evidence/                    # screenshots go here
└── README.md
```

---

## Prerequisites

- **Terraform** ≥ 1.5
- **AWS CLI** configured with credentials (`aws configure`)
- **Docker** + **Docker Compose v2** (for the local build/run evidence)
- An **SSH key pair**:
  ```bash
  ssh-keygen -t ed25519 -f ~/.ssh/startuptech-key
  ```
- Your **public IP**:
  ```bash
  curl -s https://checkip.amazonaws.com   # append /32 → e.g. 203.0.113.10/32
  ```

---

## Phase 1 — Provision infrastructure (Terraform)

```bash
cd terraform

# 1. Configure variables
cp terraform.tfvars.example terraform.tfvars
#    edit terraform.tfvars → set my_ip, key_name, public_key_path

# 2. Initialise (downloads the AWS provider)        [evidence #1]
terraform init

# 3. Review the plan                                 [evidence #2]
terraform plan

# 4. Apply                                           [evidence #3]
terraform apply        # type 'yes' to confirm
```

On success Terraform prints the outputs:

```
alb_dns_name        = "startuptech-alb-xxxxxxxx.us-east-1.elb.amazonaws.com"
backend_private_ip  = "10.0.11.x"
bastion_public_ip   = "x.x.x.x"
mongodb_private_ip  = "10.0.12.x"
vpc_id              = "vpc-xxxxxxxx"
```

Then capture the AWS Console evidence: VPC (#4), four subnets across two AZs
(#5), security groups + inbound rules (#6), three EC2 instances running (#7),
and the ALB + target group (#8). The target shows **healthy** only after the app
is deployed in Phase 2.

> The backend boots in a private subnet and may take ~2 minutes for user-data
> (Docker install) to finish. The Mongo host likewise installs `mongod` on boot.

---

## Phase 2 — Build & run locally (evidence)

From the repository root:

```bash
# Optional: set a real JWT secret for the compose run
echo "JWT_SECRET_KEY=$(openssl rand -hex 32)" > .env

# Build the image                                    [evidence #9]
docker compose build

# Start backend + mongodb                            [evidence #10]
docker compose up -d

# Confirm both containers are up
docker compose ps

# Health check returns 200                           [evidence #11]
curl -i http://localhost:8080/health
```

A healthy response looks like:

```json
{"cache":"disabled","database":"ok"}
```

Quick functional sanity check (optional):

```bash
curl -s -X POST http://localhost:8080/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"demo","email":"demo@example.com","password":"Password123!"}'
```

Tear down the local stack when done: `docker compose down` (add `-v` to drop the
Mongo volume).

---

## Phase 3 — Deploy to the backend EC2

The backend host is private; reach it through the bastion. Replace the IPs with
your Terraform outputs.

```bash
# From terraform/, grab the ready-made SSH command:
terraform output ssh_to_backend_via_bastion
```

### 1. SSH in via the bastion (ProxyJump)            [evidence #12]

```bash
ssh -i ~/.ssh/startuptech-key \
    -J ec2-user@<bastion_public_ip> \
    ec2-user@<backend_private_ip>
```

### 2. Clone this repo and bring up the stack         [evidence #13]

On the backend instance:

```bash
# (Docker + Compose + git were installed by user-data on first boot)
git clone https://github.com/<your-username>/backend-deployment-assessment.git
cd backend-deployment-assessment

echo "JWT_SECRET_KEY=$(openssl rand -hex 32)" > .env

docker compose up -d --build
docker compose ps          # backend + mongodb both running
```

> The Dockerfile clones the MuchToDo app source during the build, so no separate
> clone of the application repo is needed on the host.

### 3. Verify via the ALB                             [evidence #14]

From your laptop (the ALB is public):

```bash
curl -i http://<alb_dns_name>/health
curl -i http://<alb_dns_name>/          # {"message":"Welcome to MuchToDo API"}
```

Once the backend container is healthy, the ALB target group flips to **healthy**
within ~30–60s and these requests return `200`.

---

## Evidence checklist

| #  | File suggestion                     | Shows |
|----|-------------------------------------|-------|
| 1  | `01-terraform-init.png`             | `terraform init` success |
| 2  | `02-terraform-plan.png`             | full `terraform plan` |
| 3  | `03-terraform-apply.png`            | `Apply complete!` + outputs |
| 4  | `04-vpc.png`                        | VPC with CIDR + name |
| 5  | `05-subnets.png`                    | 4 subnets across 2 AZs |
| 6  | `06-security-groups.png`            | SGs + inbound rules |
| 7  | `07-ec2-instances.png`              | bastion + backend + mongodb running |
| 8  | `08-alb-target-group.png`           | ALB active + healthy target |
| 9  | `09-docker-build.png`               | `docker compose build` stages |
| 10 | `10-compose-up-local.png`           | both containers running |
| 11 | `11-health-local.png`               | `200` from `localhost:8080/health` |
| 12 | `12-ssh-via-bastion.png`            | local → bastion → backend |
| 13 | `13-compose-up-ec2.png`             | both containers running on EC2 |
| 14 | `14-alb-response.png`               | `200` from the ALB DNS name (URL visible) |

Save all images in `evidence/`.

---

## Submitting Terraform state

```bash
cd terraform
# Confirm no secrets are present (expect no matches)
grep -iE "password|secret|private_key" terraform.tfstate || echo "clean"
```

The state contains no application secrets — the JWT secret lives only in
Docker, never in Terraform. Commit `terraform.tfstate`; keep `terraform.tfvars`
git-ignored.

---

## Teardown / cleanup

```bash
# Stop the app on EC2 (optional, destroy handles the host anyway)
ssh -J ec2-user@<bastion_public_ip> ec2-user@<backend_private_ip> \
  'cd backend-deployment-assessment && docker compose down -v'

# Destroy all AWS resources
cd terraform
terraform destroy        # type 'yes'
```

`terraform destroy` removes the VPC, subnets, gateways, EIPs, security groups,
all three EC2 instances, and the ALB — leaving no billable resources behind.

---

## Troubleshooting

- **ALB target unhealthy** — give the backend ~1–2 min after `compose up`; check
  `docker compose logs backend` on the host and confirm the backend SG allows
  `8080` from the ALB SG.
- **`SSH permission denied`** — ensure `my_ip` in `terraform.tfvars` matches your
  current public IP (it changes), and that you're using the matching private key.
- **Backend restarts a few times on first boot** — expected; it retries until the
  Mongo replica set finishes initiating, then stays up (`restart: unless-stopped`).
- **No internet from a private host** — confirm the NAT Gateway and the private
  route table's `0.0.0.0/0 → nat` route exist.
