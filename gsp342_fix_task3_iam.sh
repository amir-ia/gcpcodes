#!/bin/bash
set -euo pipefail

# ============================================================
# GSP342 - Implement Cloud Security Fundamentals Challenge Lab
# Fix for Task 3: Bind required roles to service account
#
# Expected by this lab:
#   Custom role:     orca_storage_editor_367
#   Service account: orca-private-cluster-180-sa
#   Region/Zone:     us-west1 / us-west1-b
# ============================================================

PROJECT_ID="$(gcloud config get-value project)"
REGION="us-west1"
ZONE="us-west1-b"

CUSTOM_ROLE_ID="orca_storage_editor_367"
SERVICE_ACCOUNT_ID="orca-private-cluster-180-sa"
SERVICE_ACCOUNT_EMAIL="${SERVICE_ACCOUNT_ID}@${PROJECT_ID}.iam.gserviceaccount.com"

echo "Project: ${PROJECT_ID}"
echo "Service account: ${SERVICE_ACCOUNT_EMAIL}"
echo "Custom role: projects/${PROJECT_ID}/roles/${CUSTOM_ROLE_ID}"

gcloud config set compute/region "${REGION}" >/dev/null
gcloud config set compute/zone "${ZONE}" >/dev/null

echo "Checking service account exists..."
gcloud iam service-accounts describe "${SERVICE_ACCOUNT_EMAIL}" >/dev/null

echo "Checking custom role exists..."
gcloud iam roles describe "${CUSTOM_ROLE_ID}" --project="${PROJECT_ID}" >/dev/null

echo "Binding required built-in roles..."

gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${SERVICE_ACCOUNT_EMAIL}" \
  --role="roles/monitoring.viewer" \
  --quiet

gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${SERVICE_ACCOUNT_EMAIL}" \
  --role="roles/monitoring.metricWriter" \
  --quiet

gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${SERVICE_ACCOUNT_EMAIL}" \
  --role="roles/logging.logWriter" \
  --quiet

echo "Binding custom storage role..."

gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${SERVICE_ACCOUNT_EMAIL}" \
  --role="projects/${PROJECT_ID}/roles/${CUSTOM_ROLE_ID}" \
  --quiet

echo ""
echo "Current IAM bindings for ${SERVICE_ACCOUNT_EMAIL}:"
gcloud projects get-iam-policy "${PROJECT_ID}" \
  --flatten="bindings[].members" \
  --filter="bindings.members:serviceAccount:${SERVICE_ACCOUNT_EMAIL}" \
  --format="table(bindings.role)"

echo ""
echo "DONE. Now click 'Check my progress' for Task 3."
