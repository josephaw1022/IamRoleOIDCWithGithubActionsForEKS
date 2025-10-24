#!/usr/bin/env bash
set -euo pipefail

: "${ACCOUNT_ID:?ACCOUNT_ID is required}"
: "${GITHUB_ORG:?GITHUB_ORG is required}"
: "${GITHUB_REPO:?GITHUB_REPO is required}"
: "${GITHUB_REFS_CSV:?GITHUB_REFS_CSV is required}"
: "${ROLE_NAME:?ROLE_NAME is required}"
GITHUB_ENVS_CSV="${GITHUB_ENVS_CSV:-}"

TRUST_POLICY_FILE="trust-policy-github-oidc.json"
POLICY_FILE="policy-eks-basic-access.json"

trim() { echo -n "$1" | awk '{$1=$1};1'; }

SUB_PATTERNS=()

IFS=',' read -r -a _refs <<< "$GITHUB_REFS_CSV"
for r in "${_refs[@]}"; do
  rt="$(trim "$r")"
  [[ -n "$rt" ]] && SUB_PATTERNS+=("repo:${GITHUB_ORG}/${GITHUB_REPO}:ref:${rt}")
done

IFS=',' read -r -a _envs <<< "${GITHUB_ENVS_CSV}"
for e in "${_envs[@]}"; do
  et="$(trim "$e")"
  [[ -n "$et" ]] && SUB_PATTERNS+=("repo:${GITHUB_ORG}/${GITHUB_REPO}:environment:${et}")
done

if [[ ${#SUB_PATTERNS[@]} -eq 0 ]]; then
  echo "No valid sub patterns from GITHUB_REFS_CSV/GITHUB_ENVS_CSV" >&2
  exit 1
fi

SUB_JSON=$(printf '"%s",' "${SUB_PATTERNS[@]}")
SUB_JSON="[${SUB_JSON%,}]"

rm -f "$TRUST_POLICY_FILE" "$POLICY_FILE"

cat > "$TRUST_POLICY_FILE" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": ${SUB_JSON}
        }
      }
    }
  ]
}
EOF

cat > "$POLICY_FILE" <<'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "eks:DescribeCluster"
      ],
      "Resource": "*"
    }
  ]
}
EOF

if aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
  aws iam update-assume-role-policy \
    --role-name "$ROLE_NAME" \
    --policy-document "file://${TRUST_POLICY_FILE}"
else
  aws iam create-role \
    --role-name "$ROLE_NAME" \
    --assume-role-policy-document "file://${TRUST_POLICY_FILE}" \
    --description "GitHub Actions OIDC role for EKS deployments" \
    >/dev/null
fi

aws iam put-role-policy \
  --role-name "$ROLE_NAME" \
  --policy-name eks-basic-access \
  --policy-document "file://${POLICY_FILE}"

aws iam get-role --role-name "$ROLE_NAME" --query 'Role.Arn' --output text
