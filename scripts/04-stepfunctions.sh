#!/usr/bin/env bash
set -euo pipefail

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/stepfunctions-role"
TMP_DEF=$(mktemp)

echo "==> Substituting REGION and ACCOUNT_ID into state-machine.json"
sed -e "s/REGION/${REGION}/g" -e "s/ACCOUNT_ID/${ACCOUNT_ID}/g" \
  "$(dirname "$0")/../stepfunctions/state-machine.json" > "${TMP_DEF}"

echo "==> Creating/updating state machine CapstoneAutoRemediation"
if aws stepfunctions describe-state-machine \
     --state-machine-arn "arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:CapstoneAutoRemediation" \
     --region "${REGION}" >/dev/null 2>&1; then
  aws stepfunctions update-state-machine \
    --state-machine-arn "arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:CapstoneAutoRemediation" \
    --definition "file://${TMP_DEF}" \
    --role-arn "${ROLE_ARN}" \
    --region "${REGION}" \
    --query '{updateDate:updateDate,revisionId:revisionId}' --output json
else
  aws stepfunctions create-state-machine \
    --name CapstoneAutoRemediation \
    --definition "file://${TMP_DEF}" \
    --role-arn "${ROLE_ARN}" \
    --region "${REGION}" \
    --query '{stateMachineArn:stateMachineArn,creationDate:creationDate}' --output json
fi

rm -f "${TMP_DEF}"
echo "==> Done. Verify in Console -> Step Functions."