#!/usr/bin/env bash
set -euo pipefail

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/lambda-role"

echo "==> Packaging lambda/lambda.py"
cd "$(dirname "$0")/../lambda"
rm -f function.zip
zip -q function.zip lambda.py
cd - > /dev/null

echo "==> Creating function CapstoneEvaluator (or updating if it exists)"
if aws lambda get-function --function-name CapstoneEvaluator --region "${REGION}" >/dev/null 2>&1; then
  aws lambda update-function-code \
    --function-name CapstoneEvaluator \
    --zip-file fileb://lambda/function.zip \
    --region "${REGION}" > /dev/null
  echo "    Updated existing function."
else
  aws lambda create-function \
    --function-name CapstoneEvaluator \
    --runtime python3.11 \
    --role "${ROLE_ARN}" \
    --handler lambda.lambda_handler \
    --zip-file fileb://lambda/function.zip \
    --timeout 30 \
    --region "${REGION}" > /dev/null
  echo "    Created new function."
fi

echo "==> Waiting for function to become Active"
aws lambda wait function-active \
  --function-name CapstoneEvaluator \
  --region "${REGION}"

echo "==> Enabling X-Ray active tracing"
aws lambda update-function-configuration \
  --function-name CapstoneEvaluator \
  --tracing-config Mode=Active \
  --region "${REGION}" \
  --query 'TracingConfig' --output json

echo "==> Waiting for configuration update to settle"
aws lambda wait function-updated \
  --function-name CapstoneEvaluator \
  --region "${REGION}"

echo "==> Done. Function is Active with X-Ray tracing enabled."