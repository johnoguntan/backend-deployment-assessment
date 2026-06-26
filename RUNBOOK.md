# RUNBOOK — One-Night Execution

Do these phases in order. 📸 marks where to capture each of the 14 evidence shots.
Active time ≈ 1.5–2 h; the rest is AWS provisioning waits you fill with other steps.

Keep two terminals open: **LOCAL** (your laptop) and **EC2** (opened in Phase F).

---

## Phase A — Local prep (~15 min)

```bash
# 1. Confirm tools
terraform version && aws --version && docker --version && docker compose version

# 2. Confirm AWS creds work
aws sts get-caller-identity

# 3. SSH key
ssh-keygen -t ed25519 -f ~/.ssh/startuptech-key      # press enter twice (no passphrase)

# 4. Your public IP (note it down, you'll need /32)
curl -s https://checkip.amazonaws.com
```

```bash
# 5. Unzip the repo, configure variables
cd backend-deployment-assessment/terraform
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars:
#   my_ip           = "<the IP from step 4>/32"
#   key_name        = "startuptech-key"
#   public_key_path = "~/.ssh/startuptech-key.pub"

# 6. Dry run — catch errors BEFORE touching AWS
terraform init && terraform validate && terraform fmt -check
```

If validate/build errors → stop, fix, don't proceed.

---

## Phase B — Push repo to GitHub (~5 min)  ⚠️ must happen before Phase G

The backend EC2 clones this repo from GitHub, so it has to exist there first.
Make it **public** (simplest) or use the scp fallback in Phase G.

```bash
cd ..    # repo root
git init && git add -A && git commit -m "MuchToDo backend deployment"

# with GitHub CLI:
gh repo create backend-deployment-assessment --public --source=. --push
# or manually create the repo on github.com then:
#   git remote add origin https://github.com/<you>/backend-deployment-assessment.git
#   git branch -M main && git push -u origin main
```

Confirm `terraform.tfvars` did NOT get pushed (it's git-ignored).

---

## Phase C — Provision AWS (~10 min + ~4 min apply)

```bash
cd terraform
terraform init          # 📸 #1  (init success / provider download)
terraform plan          # 📸 #2  (full plan)
terraform apply         # type yes …  📸 #3  (Apply complete! + outputs)
```

Copy the outputs somewhere — you'll reuse them:

```bash
terraform output
# alb_dns_name, bastion_public_ip, backend_private_ip, mongodb_private_ip
```

Instances now run user-data (Docker / Mongo install). **Give them ~3 min.** Use
that time for Phase D.

---

## Phase D — Local Docker evidence (~10 min, no AWS needed)

Run while AWS finishes provisioning.

```bash
cd ..    # repo root
echo "JWT_SECRET_KEY=$(openssl rand -hex 32)" > .env

docker compose build              # 📸 #9   (build stages complete)
docker compose up -d              # 📸 #10  (after: docker compose ps → both Up)
docker compose ps

curl -i http://localhost:8080/health   # 📸 #11  (200 + {"database":"ok",...})

docker compose down               # clean up local stack
```

If health isn't 200 immediately, wait ~20 s for Mongo's replica set to initiate.

---

## Phase E — AWS Console evidence (~10 min)

In the AWS Console (same region as `aws_region`):

- VPC → `startuptech-vpc`, CIDR 10.0.0.0/16          📸 #4
- Subnets → 4 subnets, 2 public + 2 private, 2 AZs    📸 #5
- Security Groups → all 4, expand inbound rules       📸 #6
- EC2 → Instances → bastion + backend + mongodb running  📸 #7

(Target group healthy = #8, done in Phase H after deploy.)

---

## Phase F — SSH to backend via bastion (~5 min)

```bash
# from terraform/ you can copy the exact command:
terraform output ssh_to_backend_via_bastion

ssh -i ~/.ssh/startuptech-key \
    -J ec2-user@<bastion_public_ip> \
    ec2-user@<backend_private_ip>
```

📸 #12 — the terminal showing the jump (local → bastion → backend).

If `Permission denied`: your IP changed since apply. Re-run `curl https://checkip.amazonaws.com`,
update `my_ip` in tfvars, `terraform apply`, retry.

---

## Phase G — Deploy on the backend EC2 (~10 min)

On the **EC2** terminal (you're now on the backend host):

```bash
# Docker + swap + git were installed by user-data. Verify:
docker --version && docker compose version

git clone https://github.com/<you>/backend-deployment-assessment.git
cd backend-deployment-assessment

echo "JWT_SECRET_KEY=$(openssl rand -hex 32)" > .env

docker compose up -d --build      # build takes a few min on t3.micro (swap covers RAM)
docker compose ps                 # 📸 #13  (backend + mongodb both Up/healthy)
```

Wait until `backend` shows healthy before screenshotting (Mongo RS init first).
If `docker` says permission denied, prefix commands with `sudo`.

**scp fallback** (if you kept the repo private): from LOCAL, instead of cloning:
```bash
scp -i ~/.ssh/startuptech-key -o ProxyJump=ec2-user@<bastion_public_ip> \
    -r backend-deployment-assessment ec2-user@<backend_private_ip>:~/
```

---

## Phase H — Verify via ALB + healthy target (~10 min)

From **LOCAL** (the ALB is public):

```bash
curl -i http://<alb_dns_name>/health      # 📸 #14  (200, ALB URL visible in terminal)
curl -i http://<alb_dns_name>/            # {"message":"Welcome to MuchToDo API"}
```

Then AWS Console → EC2 → Target Groups → `startuptech-backend-tg` → Targets:
wait 30–60 s for **healthy**.   📸 #8  (ALB active + target healthy)

---

## Phase I — Submit (~10 min)

```bash
# Put all screenshots in evidence/ then:
cd terraform
grep -iE "password|secret|private_key" terraform.tfstate || echo "state clean"

cd ..
cp terraform/terraform.tfstate ./terraform/terraform.tfstate   # ensure it's tracked
git add -A
git commit -m "Add evidence and terraform state"
git push
```

Confirm on GitHub: `terraform.tfvars` absent, `terraform.tfstate` present, all 14
screenshots in `evidence/`.

Then submit the repo URL: https://forms.gle/PjQKCsSHUv5DEx8NA
Deadline: 28th June 23:59 WAT.

---

## Teardown (after grading / to stop billing)

```bash
cd terraform && terraform destroy      # type yes
```

NAT Gateway + 2 EIPs + 3 instances + ALB bill hourly — destroy once you're done.
