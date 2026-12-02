#!/usr/bin/env bash
set -euo pipefail

REGION=$(aws configure get region)

echo "==> Creating DLQ: capstone-audit-dlq"
DLQ_URL=$(aws sqs create-queue \
  --queue-name capstone-audit-dlq \
  --region "${REGION}" \
  --query 'QueueUrl' --output text)
echo "    DLQ: ${DLQ_URL}"

DLQ_ARN=$(aws sqs get-queue-attributes \
  --queue-url "${DLQ_URL}" \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text)

echo "==> Creating main queue: capstone-audit-queue with redrive to DLQ"
MAIN_URL=$(aws sqs create-queue \
  --queue-name capstone-audit-queue \
  --region "${REGION}" \
  --attributes "{\"RedrivePolicy\":\"{\\\"deadLetterTargetArn\\\":\\\"${DLQ_ARN}\\\",\\\"maxReceiveCount\\\":\\\"3\\\"}\"}" \
  --query 'QueueUrl' --output text)
echo "    Main: ${MAIN_URL}"

echo "==> Creating Kinesis stream: capstone-event-stream"
aws kinesis create-stream \
  --stream-name capstone-event-stream \
  --shard-count 1 \
  --region "${REGION}" || echo "Stream already exists, continuing."

echo "==> Waiting for stream to become ACTIVE"
aws kinesis wait stream-exists --stream-name capstone-event-stream --region "${REGION}"

echo "==> Done. Verify in Console -> SQS and Kinesis."