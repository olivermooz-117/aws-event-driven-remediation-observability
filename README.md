# AWS Event-Driven Auto-Remediation & Observability

An AWS capstone project that detects security-group configuration drift, routes non-compliant AWS Config events to independent event destinations, evaluates remediation eligibility, and invokes Systems Manager Automation for eligible security groups.

The solution combines event routing, durable messaging, streaming, workflow orchestration, remediation, logging, and tracing.

## Project at a glance

| Item | Implementation |
|---|---|
| AWS Region used by the deployment | `us-east-2` (US East - Ohio) |
| Detection | AWS Config managed rule `INCOMING_SSH_DISABLED`, named `restricted-ssh` |
| Event routing | Amazon EventBridge rule `ConfigNonCompliantRule` |
| Event destinations | Step Functions, SQS, and Kinesis |
| Evaluator | AWS Lambda function `CapstoneEvaluator` |
| Remediation | Systems Manager Automation runbook `AWS-DisablePublicAccessForSecurityGroup` |
| Observability | CloudWatch Logs/alarms and AWS X-Ray tracing |

> **Deployment note:** This repository contains account-specific IAM ARNs and an account-specific SSM role ARN in the state-machine definition. Review and replace those values before deploying it in another AWS account. The shell scripts read the active AWS account and configured region, but that does not automatically rewrite every hard-coded ARN in the JSON files.

## Architecture

```mermaid
flowchart TD
    A["AWS Config<br/>restricted-ssh managed rule"] -->|"NON_COMPLIANT event"| B["Amazon EventBridge<br/>ConfigNonCompliantRule"]

    B -->|"Target 1"| C["AWS Step Functions<br/>CapstoneAutoRemediation"]
    B -->|"Target 2"| D["Amazon SQS<br/>capstone-audit-queue"]
    D --> E["Dead-letter queue<br/>capstone-audit-dlq"]
    B -->|"Target 3"| F["Amazon Kinesis<br/>capstone-event-stream"]

    C --> G["AWS Lambda<br/>CapstoneEvaluator"]
    G -->|"Eligible security group"| H["Systems Manager Automation<br/>AWS-DisablePublicAccessForSecurityGroup"]
    H --> I["Security-group ingress remediation"]

    G -->|"Compliant / unsupported / missing ID"| J["No remediation"]
    G -.->|"Logs"| K["Amazon CloudWatch"]
    G -.->|"Active tracing"| L["AWS X-Ray"]
    C -.->|"Execution history"| M["Step Functions console"]
```

### Event and remediation flow

1. **Detect:** AWS Config evaluates the `restricted-ssh` managed rule. The rule uses the AWS managed identifier `INCOMING_SSH_DISABLED`.
2. **Filter and fan out:** EventBridge matches Config Rules Compliance Change events whose `newEvaluationResult.complianceType` is `NON_COMPLIANT`. It sends the event to three targets: Step Functions, SQS, and Kinesis.
3. **Evaluate:** Step Functions invokes `CapstoneEvaluator`. The Lambda extracts compliance type, resource ID, and resource type from the Config event.
4. **Guard the remediation path:** The evaluator sets `remediate: true` only when the event is non-compliant, the resource type is `AWS::EC2::SecurityGroup`, and a resource ID is present. Other events return without starting remediation.
5. **Remediate and verify:** For an eligible security group, Step Functions starts the AWS-owned SSM Automation runbook and passes `ssm-automation-role`. It captures the Automation execution ID, waits 10 seconds, and checks the execution status. The state machine has a 900-second overall timeout.

The SQS main queue is configured with a redrive policy to `capstone-audit-dlq` after three receives. The Kinesis stream is created with one shard by the current setup script.

## Repository structure

```text
.
├── README.md
├── docs/
│   └── architecture/              # Placeholder directory; no architecture PNG is committed yet
├── iam/
│   ├── ssm-automation-policy.json
│   ├── ssm-automation-trust.json
│   ├── stepfunctions-policy.json
│   └── *.before.json              # Saved pre-change policy snapshots
├── lambda/
│   └── lambda.py
├── screenshots/
│   ├── 01-config-rule.png
│   ├── cloudwatch-alarms.png
│   ├── config-rule.png.png
│   ├── eventbridge-targets.png
│   ├── kinesis-records.png
│   ├── lambda-logs.png
│   ├── sqs-messages.png
│   ├── stepfunctions-graph.png
│   ├── stepfunctions-success.png
│   └── xray-trace.png
├── scripts/
│   ├── 01-config.sh
│   ├── 02-sqs-kinesis.sh
│   ├── 03-lambda.sh
│   ├── 04-stepfunctions.sh
│   └── 05-eventbridge.sh
└── stepfunctions/
    └── state-machine.json
```

## Screenshot evidence

The following images are committed under `screenshots/`. The links below use the repository paths exactly as they exist on the `main` branch.

### AWS Config

![AWS Config rule evidence](screenshots/01-config-rule.png)

![Additional AWS Config rule evidence](screenshots/config-rule.png.png)

### Event routing and messaging

![EventBridge targets](screenshots/eventbridge-targets.png)

![Messages in the SQS audit queue](screenshots/sqs-messages.png)

![Records in the Kinesis event stream](screenshots/kinesis-records.png)

### Evaluation and orchestration

![Lambda evaluator logs](screenshots/lambda-logs.png)

![Step Functions workflow graph](screenshots/stepfunctions-graph.png)

![Step Functions successful execution](screenshots/stepfunctions-success.png)

### Observability

![CloudWatch alarms](screenshots/cloudwatch-alarms.png)

![AWS X-Ray trace](screenshots/xray-trace.png)

> The filename `config-rule.png.png` is intentionally referenced as committed; it has a duplicated extension in the repository. Rename the file and update this link together if you choose to clean it up.

## Prerequisites

- An AWS account with permissions to create and configure AWS Config, S3, EventBridge, SQS, Kinesis, Lambda, Step Functions, IAM, Systems Manager Automation, CloudWatch, and X-Ray resources.
- AWS CLI v2 configured with credentials for the target account.
- The target region configured in the AWS CLI. The scripts use `aws configure get region`; the deployment and IAM JSON currently target `us-east-2`.
- The IAM roles listed below must exist before running the scripts. The current scripts do not create all of these roles.
- The AWS-owned SSM runbook `AWS-DisablePublicAccessForSecurityGroup` must be available and usable in the selected region.

### IAM roles expected by the scripts

| Role | Trusted service | Purpose |
|---|---|---|
| `aws-config-role` | AWS Config (`config.amazonaws.com`) | Allows Config to record resources and deliver snapshots/history to the S3 bucket |
| `lambda-role` | Lambda (`lambda.amazonaws.com`) | Lambda execution, CloudWatch logging, and X-Ray tracing |
| `stepfunctions-role` | Step Functions (`states.amazonaws.com`) | Invoke the evaluator, start SSM Automation, read its execution status, and pass the automation role |
| `eventbridge-target-role` | EventBridge (`events.amazonaws.com`) | Start the state machine and publish to SQS and Kinesis |
| `ssm-automation-role` | Systems Manager (`ssm.amazonaws.com`) | Allows the AWS-owned Automation runbook to inspect and remediate the target security group |

The repository includes policy/trust JSON for the Step Functions role and SSM Automation role. It does not include complete role-creation scripts or all trust/permission documents for the Config, Lambda, and EventBridge roles. Configure those prerequisites separately.

For an existing `stepfunctions-role`, the repository policy can be installed with:

```bash
aws iam put-role-policy \
  --role-name stepfunctions-role \
  --policy-name sfn-invoke-and-remediate \
  --policy-document file://iam/stepfunctions-policy.json
```

For an existing `ssm-automation-role`, the included trust and inline policy can be applied with:

```bash
aws iam update-assume-role-policy \
  --role-name ssm-automation-role \
  --policy-document file://iam/ssm-automation-trust.json

aws iam put-role-policy \
  --role-name ssm-automation-role \
  --policy-name ssm-security-group-remediation \
  --policy-document file://iam/ssm-automation-policy.json
```

Review the SSM policy against the current runbook steps and an actual successful Automation execution before removing any existing broader permissions. The included JSON is a permissions definition; it is not evidence by itself that every runbook action is covered.

## Deployment

Run the scripts from the repository root, in order. They assume the prerequisite IAM roles already exist.

```bash
# Confirm the AWS identity and region first.
aws sts get-caller-identity
aws configure get region

# 1. Configure AWS Config and its S3 delivery bucket/rule.
bash scripts/01-config.sh

# 2. Create the SQS audit queue, DLQ, and Kinesis stream.
bash scripts/02-sqs-kinesis.sh

# 3. Package and create/update the Lambda evaluator; enable active X-Ray tracing.
bash scripts/03-lambda.sh

# 4. Create/update the Step Functions state machine.
bash scripts/04-stepfunctions.sh

# 5. Create/update the EventBridge rule and attach its three targets.
bash scripts/05-eventbridge.sh
```

### Validate the state-machine definition before deployment

The deployment script substitutes `REGION` and `ACCOUNT_ID` in the Lambda ARN. Validate the rendered definition before running the Step Functions deployment script:

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
TMP_DEF=$(mktemp)

sed \
  -e "s/REGION/${REGION}/g" \
  -e "s/ACCOUNT_ID/${ACCOUNT_ID}/g" \
  stepfunctions/state-machine.json > "$TMP_DEF"

aws stepfunctions validate-state-machine-definition \
  --definition "file://${TMP_DEF}" \
  --type STANDARD \
  --severity WARNING \
  --region "$REGION" \
  --output json

rm -f "$TMP_DEF"
```

The checked-in state-machine file currently contains an account-specific ARN for `ssm-automation-role` in its `AutomationAssumeRole` parameter. Replace that ARN when deploying to a different account. The IAM policy JSON files also contain account and region values that must be reviewed.

## Verification

Useful checks after deployment:

```bash
# Config rule
aws configservice describe-config-rules \
  --config-rule-names restricted-ssh

# EventBridge rule targets
aws events list-targets-by-rule \
  --rule ConfigNonCompliantRule

# Lambda deployment state
aws lambda get-function-configuration \
  --function-name CapstoneEvaluator \
  --query '{State:State,LastUpdateStatus:LastUpdateStatus,LastModified:LastModified}'

# Step Functions state machine
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
aws stepfunctions describe-state-machine \
  --state-machine-arn "arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:CapstoneAutoRemediation" \
  --query '{status:status,roleArn:roleArn}'

# Recent workflow executions
aws stepfunctions list-executions \
  --state-machine-arn "arn:aws:states:${REGION}:${ACCOUNT_ID}:stateMachine:CapstoneAutoRemediation" \
  --max-results 10 \
  --output table
```

### Validation status

The latest validation performed during repository development confirmed:

- The deployed Lambda package hash matched the local ZIP package hash.
- A direct compliant-event Lambda invocation extracted the expected security-group ID and returned `remediate: false`.
- A compliant event passed through the updated Step Functions workflow and completed with `SUCCEEDED`.
- The state-machine definition was accepted by `validate-state-machine-definition` with no diagnostics.

**End-to-end remediation is not yet marked as verified.** A historical execution, created before the updated Step Functions policy and state machine were deployed, failed with `Ssm.AccessDeniedException` on `ssm:StartAutomationExecution` for the AWS-owned public runbook document. Re-run IAM permission checks and a controlled test against a dedicated, disposable security group before claiming a successful remediation. Do not use a production security group for this test.

## Operational and security notes

- EventBridge currently filters only `NON_COMPLIANT` Config rule events.
- The evaluator is intentionally limited to `AWS::EC2::SecurityGroup` resources with a non-empty resource ID.
- The state machine polls SSM Automation every 10 seconds and has a 900-second overall timeout. Review the SSM terminal statuses supported by the runbook and add explicit failure/success branches for any terminal statuses not currently handled.
- The current setup scripts do not provision every IAM role or all CloudWatch alarms shown in the screenshots. Treat those as prerequisites or separately configured observability resources.
- The Kinesis stream is created with one shard; scale capacity and retention deliberately for a larger workload.
- Review S3 bucket access, IAM trust conditions, PassRole scope, CloudWatch log retention, and the SSM Automation role before adapting this capstone for production.
- No automated test suite or teardown script is currently included in the repository.

## Cleanup

There is no automated teardown script. Before deleting resources, identify dependencies and inspect retained data. In particular, check the Config delivery S3 bucket, queue messages/DLQ, Kinesis retention, Lambda log groups, Step Functions executions, and IAM roles before removing anything.

---

## License

No license file is currently present in the repository. Add a license if you intend to permit reuse or redistribution.
