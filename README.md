# GitHub Actions OIDC → EKS Configuration

This repository automates the setup required to connect **GitHub Actions** to an **Amazon EKS cluster** securely using **IAM roles** and **OIDC federation**.

It bootstraps three key AWS resources and access mappings:

1. **OIDC provider** for GitHub Actions (`token.actions.githubusercontent.com`)
2. **IAM role** trusted by that OIDC provider (assumed by GitHub Actions workflows)
3. **EKS access entry** granting that IAM role permission to deploy to your cluster

All steps are handled through a `Makefile` with idempotent targets, so you can re-run them safely at any time.

---

## 🧭 What This Repository Does

This repo configures your AWS environment so that your GitHub Actions workflows can authenticate directly to AWS (via OIDC) and deploy workloads to an EKS cluster **without long-lived AWS keys**.

In short:

* You get an OIDC identity provider registered in IAM for GitHub.
* A GitHub Actions–specific IAM role is created (trusted by that provider).
* That role is granted scoped access to your EKS cluster via the Access Entry API.

After this setup, your GitHub workflows can use:

```yaml
- uses: aws-actions/configure-aws-credentials@v4
  with:
    role-to-assume: arn:aws:iam::<ACCOUNT_ID>:role/github-actions-eks-deployer
    aws-region: us-east-1
```

to authenticate and run `kubectl`, `helm`, etc. against your EKS cluster securely.

---

## 🛠 Prerequisites

Before using this repository, make sure you:

1. Have the **AWS CLI** installed and configured (`aws configure`).
2. Have permissions to manage IAM and EKS (AdministratorAccess or equivalent).
3. Clone this repository locally (you know how).

---

## ⚙️ Environment Configuration

First, initialize your environment file:

```bash
make init-env
```

That copies `sample.env` → `.env`.

Then open `.env` and fill in your actual values.

Here’s an **example for an imaginary company**:

```bash
# =========================================================
# Example (Imaginary Company)
# =========================================================

# AWS account and region
ACCOUNT_ID=123456789012
AWS_REGION=us-west-2

# GitHub repository info
GITHUB_ORG=Acme-Inc
GITHUB_REPO=RocketLauncher
GITHUB_REFS_CSV=refs/heads/main,refs/heads/develop
GITHUB_ENVS_CSV=staging,production

# IAM Role name
ROLE_NAME=github-actions-eks-deployer

# EKS cluster info
EKS_CLUSTER_NAME=rocket-cluster

# Access policy (Admin)
ACCESS_POLICY_ARN=arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminPolicy
```

---

## 🚀 Running the Setup

Run the following targets in order:

```bash
make oidc     # Step 1a - Create GitHub OIDC provider in AWS
make role     # Step 1b - Create IAM role trusted by that OIDC provider
make access   # Step 1c - Grant EKS access to that IAM role
```

Or, to do all steps in sequence:

```bash
make all
```

---

## ♻️ Idempotent by Design

Every `make` target and script is idempotent — you can safely rerun them at any time to ensure resources exist and are up to date.
If a resource already exists, the scripts simply skip or update it in place.

---

## 🧹 Helpful Utilities

* `make env` — show all currently loaded `.env` values
* `make clean` — remove generated JSON policy files

---

## 🧩 Result

After successful setup:

* Your IAM OIDC provider for GitHub exists in AWS.
* Your GitHub Actions IAM role is configured and trusted.
* The role has `AmazonEKSAdminPolicy` access to your EKS cluster.

From there, GitHub Actions workflows can assume the role via OIDC and run deployment commands without storing AWS credentials.