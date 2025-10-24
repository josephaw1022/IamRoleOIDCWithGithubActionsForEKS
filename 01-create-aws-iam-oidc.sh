#!/usr/bin/env bash
set -euo pipefail

# GitHub Actions OIDC provider (fixed values)
OIDC_URL="https://token.actions.githubusercontent.com"
CLIENT_ID="sts.amazonaws.com"
# DigiCert Global Root G2 SHA-1 thumbprint used by GitHub’s OIDC TLS chain
REQUIRED_THUMB="6938fd4d98bab03faadb97b34396831e3780aea1"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
PROVIDER_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"

echo "Checking for existing OIDC provider: ${PROVIDER_ARN}"

# Does the provider exist?
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "${PROVIDER_ARN}" >/dev/null 2>&1; then
  echo "✓ Provider exists"

  # Ensure CLIENT_ID present
  HAS_CLIENT_ID=$(aws iam get-open-id-connect-provider \
    --open-id-connect-provider-arn "${PROVIDER_ARN}" \
    --query "contains(ClientIDList, '${CLIENT_ID}')" --output text)
  if [[ "${HAS_CLIENT_ID}" != "True" ]]; then
    echo "Adding client-id: ${CLIENT_ID}"
    aws iam add-client-id-to-open-id-connect-provider \
      --open-id-connect-provider-arn "${PROVIDER_ARN}" \
      --client-id "${CLIENT_ID}"
  else
    echo "✓ Client ID already present"
  fi

  # Ensure thumbprint present (must replace full list)
  CUR_THUMBS=($(aws iam get-open-id-connect-provider \
    --open-id-connect-provider-arn "${PROVIDER_ARN}" \
    --query 'ThumbprintList' --output text))

  NEED_UPDATE=true
  for t in "${CUR_THUMBS[@]}"; do
    if [[ "${t}" == "${REQUIRED_THUMB}" ]]; then NEED_UPDATE=false; break; fi
  done

  if [[ "${NEED_UPDATE}" == true ]]; then
    echo "Updating thumbprints to include required thumbprint"
    # Build a unique set containing current + required
    UNIQUE=()
    SEEN=""
    for t in "${CUR_THUMBS[@]}" "${REQUIRED_THUMB}"; do
      [[ -z "${t}" ]] && continue
      if [[ ! " ${SEEN} " =~ " ${t} " ]]; then
        UNIQUE+=("${t}")
        SEEN+=" ${t}"
      fi
    done
    aws iam update-open-id-connect-provider-thumbprint \
      --open-id-connect-provider-arn "${PROVIDER_ARN}" \
      --thumbprint-list "${UNIQUE[@]}"
  else
    echo "✓ Required thumbprint already present"
  fi

else
  echo "Creating OIDC provider..."
  aws iam create-open-id-connect-provider \
    --url "${OIDC_URL}" \
    --client-id-list "${CLIENT_ID}" \
    --thumbprint-list "${REQUIRED_THUMB}"
  echo "✓ Created ${PROVIDER_ARN}"
fi

# Show final state (optional)
aws iam get-open-id-connect-provider --open-id-connect-provider-arn "${PROVIDER_ARN}" --output json
