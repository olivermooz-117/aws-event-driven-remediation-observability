#!/usr/bin/env bash
set -euo pipefail

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
RULE_NAME="ConfigNonCompliantRule"

SFN_ARN="arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:CapstoneAutoRemediation"
SQS_ARN="arn:aws:sqs:${REGION}:${ACCOUNT_ID}:capstone-audit-queue"
KIN_ARN="arn:aws:kinesis:${REGION}:${ACCOUNT_ID}:stream/capstone-event-stream"

echo "==> Creating EventBridge rule: ${RULE_NAME}"
aws events put-rule \
  --name "${RULE_NAME}" \
  --region "${REGION}" \
  --event-pattern '{
    "source": ["aws.config"],
    "detail-type": ["Config Rules Compliance Change"],
    "detail": {
      "configRuleName": ["restricted-ssh"],
      "resourceType": ["AWS::EC2::SecurityGroup"],
      "newEvaluationResult": {
        "complianceType": ["NON_COMPLIANT"]
      }
    }
  }'

echo "==> Attaching 3 targets (fan-out): Step Functions, SQS, Kinesis"
aws events put-targets \
  --rule "${RULE_NAME}" \
  --region "${REGION}" \
  --targets "[
    {\"Id\":\"1-stepfunctions\",\"Arn\":\"${SFN_ARN}\",\"RoleArn\":\"arn:aws:iam::${ACCOUNT_ID}:role/eventbridge-target-role\"},
    {\"Id\":\"2-sqs\",\"Arn\":\"${SQS_ARN}\",\"RoleArn\":\"arn:aws:iam::${ACCOUNT_ID}:role/eventbridge-target-role\"},
    {\"Id\":\"3-kinesis\",\"Arn\":\"${KIN_ARN}\",\"RoleArn\":\"arn:aws:iam::${ACCOUNT_ID}:role/eventbridge-target-role\"}
  ]"

echo "==> Done. Verify in Console -> EventBridge -> Rules -> ${RULE_NAME}."