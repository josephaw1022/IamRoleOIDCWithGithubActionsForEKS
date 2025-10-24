# =========================
# Makefile: AWS OIDC + EKS
# =========================

SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

# Load real env if present (non-fatal)
-include .env

##@ Setup

.PHONY: help
help: ## Display this help (default). Lists all targets with their descriptions.
	@awk 'BEGIN {FS = ":.*##"; \
	printf "\nUsage:\n  make \033[36m<TARGET>\033[0m\n";} \
	/^[a-zA-Z0-9_-]+:.*##/ {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2} \
	/^##@/ {printf "\n\033[1m%s\033[0m\n", substr($$0,5)}' $(MAKEFILE_LIST)

.PHONY: init-env
init-env: ## Create .env from sample.env if it doesn't exist
	@if [ -f ".env" ]; then \
	  echo "✅ .env already exists — skipping."; \
	else \
	  cp sample.env .env && echo "📄 Created .env from sample.env"; \
	fi

.PHONY: init-env-force
init-env-force: ## Force (re)create .env from sample.env (overwrites existing)
	@cp -f sample.env .env && echo "♻️  Overwrote .env from sample.env"

##@ AWS / IAM

# Guard pattern: require variables to be set before running a target
.PHONY: guard-% 
guard-%:
	@if [ -z "${${*}}" ]; then echo "❌ Missing required env var: $* (set it in .env)"; exit 1; fi

.PHONY: oidc
oidc: guard-ACCOUNT_ID ## Step 1a — Create AWS IAM OIDC provider (uses ACCOUNT_ID)
	@echo "🔧 Running OIDC provider creation..."
	@chmod +x 01-create-aws-iam-oidc.sh
	@ACCOUNT_ID="$(ACCOUNT_ID)" ./01-create-aws-iam-oidc.sh

.PHONY: role
role: guard-ACCOUNT_ID guard-GITHUB_ORG guard-GITHUB_REPO guard-GITHUB_REFS_CSV ## Step 1b — Create/Update IAM role for GitHub OIDC → EKS
	@echo "🔧 Creating/Updating IAM role for GitHub Actions → EKS..."
	@chmod +x 02-create-iam-role-github-eks.sh
	@ACCOUNT_ID="$(ACCOUNT_ID)" \
	GITHUB_ORG="$(GITHUB_ORG)" \
	GITHUB_REPO="$(GITHUB_REPO)" \
	GITHUB_REFS_CSV="$(GITHUB_REFS_CSV)" \
	GITHUB_ENVS_CSV="$(GITHUB_ENVS_CSV)" \
	ROLE_NAME="$(ROLE_NAME)" \
	AWS_REGION="$(AWS_REGION)" \
	./02-create-iam-role-github-eks.sh


.PHONY: access
access: guard-ACCOUNT_ID guard-ROLE_NAME guard-EKS_CLUSTER_NAME guard-ACCESS_POLICY_ARN ## Step 1c — Grant EKS access via Access Entry
	@chmod +x 03-grant-eks-access-entry.sh
	@ACCOUNT_ID="$(ACCOUNT_ID)" \
	ROLE_NAME="$(ROLE_NAME)" \
	EKS_CLUSTER_NAME="$(EKS_CLUSTER_NAME)" \
	ACCESS_POLICY_ARN="$(ACCESS_POLICY_ARN)" \
	./03-grant-eks-access-entry.sh


.PHONY: all
all: oidc role access ## Run OIDC then Role creation (1a + 1b + 1c)

##@ Utilities

.PHONY: env
env: ## Show current environment values loaded for make
	@echo "ACCOUNT_ID=$(ACCOUNT_ID)"
	@echo "AWS_REGION=$(AWS_REGION)"
	@echo "GITHUB_ORG=$(GITHUB_ORG)"
	@echo "GITHUB_REPO=$(GITHUB_REPO)"
	@echo "GITHUB_REFS_CSV=$(GITHUB_REFS_CSV)"
	@echo "GITHUB_ENVS_CSV=$(GITHUB_ENVS_CSV)"
	@echo "ROLE_NAME=$(ROLE_NAME)"



.PHONY: clean
clean: ## Remove generated JSON policy files
	@rm -f trust-policy-github-oidc.json policy-eks-basic-access.json && echo "🧹 Cleaned policy files"
