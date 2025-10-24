#!/usr/bin/env bash
set -euo pipefail

: "${ACCOUNT_ID:?ACCOUNT_ID is required}"
: "${ROLE_NAME:?ROLE_NAME is required}"
: "${EKS_CLUSTER_NAME:?EKS_CLUSTER_NAME is required}"
: "${ACCESS_POLICY_ARN:?ACCESS_POLICY_ARN is required}"

ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}"

echo "Cluster:        ${EKS_CLUSTER_NAME}"
echo "Role ARN:       ${ROLE_ARN}"
echo "Access policy:  ${ACCESS_POLICY_ARN}"

# 1) Ensure access entry exists (ignore if it already exists)
if aws eks list-access-entries \
  --cluster-name "${EKS_CLUSTER_NAME}" \
  --query "contains(accessEntries[].principalArn, '${ROLE_ARN}')" \
  --output text | grep -qi true; then
  echo "Access entry already exists — skipping create."
else
  echo "Creating access entry..."
  set +e
  CREATE_OUT=$(aws eks create-access-entry \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --principal-arn "${ROLE_ARN}" \
    --type STANDARD 2>&1)
  RC=$?
  set -e
  if [[ $RC -ne 0 ]]; then
    # Idempotent ignore if it's just “already in use”
    if echo "$CREATE_OUT" | grep -q "ResourceInUseException"; then
      echo "Access entry already present (ResourceInUseException) — continuing."
    else
      echo "$CREATE_OUT" >&2
      exit $RC
    fi
  fi
fi

# 2) Ensure the desired policy is associated with cluster-wide scope
#    (If associated but scope isn't cluster, re-associate)
ASSOC_JSON=$(aws eks list-associated-access-policies \
  --cluster-name "${EKS_CLUSTER_NAME}" \
  --principal-arn "${ROLE_ARN}" \
  --output json || echo '{}')

HAS_POLICY=$(echo "$ASSOC_JSON" | jq -r --arg p "${ACCESS_POLICY_ARN}" \
  '[.associatedAccessPolicies[]? | select(.policyArn == $p)] | length > 0')

SCOPE_IS_CLUSTER=$(echo "$ASSOC_JSON" | jq -r --arg p "${ACCESS_POLICY_ARN}" '
  (.associatedAccessPolicies[]? | select(.policyArn == $p) | .accessScope.type) == "cluster"')

if [[ "$HAS_POLICY" != "true" || "$SCOPE_IS_CLUSTER" != "true" ]]; then
  # If policy attached but wrong scope, disassociate first
  if [[ "$HAS_POLICY" == "true" && "$SCOPE_IS_CLUSTER" != "true" ]]; then
    echo "Policy attached with non-cluster scope — disassociating…"
    aws eks disassociate-access-policy \
      --cluster-name "${EKS_CLUSTER_NAME}" \
      --principal-arn "${ROLE_ARN}" \
      --policy-arn "${ACCESS_POLICY_ARN}" >/dev/null
  fi

  echo "Associating access policy with cluster scope…"
  aws eks associate-access-policy \
    --cluster-name "${EKS_CLUSTER_NAME}" \
    --principal-arn "${ROLE_ARN}" \
    --policy-arn "${ACCESS_POLICY_ARN}" \
    --access-scope type=cluster >/dev/null
else
  echo "Access policy already associated with cluster scope — skipping."
fi

echo "✅ EKS access ensured for ${ROLE_ARN} on cluster ${EKS_CLUSTER_NAME}"
