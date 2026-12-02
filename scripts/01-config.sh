#!/usr/bin/env bash
set -euo pipefail

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
BUCKET="capstone-config-${ACCOUNT_ID}"

echo "==> Account: ${ACCOUNT_ID}  Region: ${REGION}"

echo "==> Creating S3 bucket for Config logs: ${BUCKET}"
aws s3 mb "s3://${BUCKET}" --region "${REGION}" || echo "Bucket already exists, continuing."

echo "==> Enabling configuration recorder"
aws configservice put-configuration-recorder \
  --configuration-recorder name=default,roleARN="arn:aws:iam::${ACCOUNT_ID}:role/aws-config-role" \
  --recording-group allSupported=true

echo "==> Creating delivery channel"
aws configservice put-delivery-channel \
  --delivery-channel name=default,s3BucketName="${BUCKET}"

echo "==> Starting configuration recorder"
aws configservice start-configuration-recorder --configuration-recorder-name default

echo "==> Creating managed rule: INCOMING_SSH_DISABLED (restricted-ssh)"
aws configservice put-config-rule --config-rule '{
  "ConfigRuleName": "restricted-ssh",
  "Source": {
    "Owner": "AWS",
    "SourceIdentifier": "INCOMING_SSH_DISABLED"
  }
}'

echo "==> Done. Verify in Console -> AWS Config -> Rules."