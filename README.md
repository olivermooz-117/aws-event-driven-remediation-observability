cat > README.md << 'ENDOFFILE'
# AWS Event-Driven Auto-Remediation & Observability

Complete event-driven DevOps solution that detects configuration drift, fans events out to multiple independent targets, automatically remediates non-compliant resources, and provides full observability.

**Account:** `325657596892`  
**Region:** `us-east-2` (Ohio)

### Services Used
- Amazon EventBridge
- AWS Config
- Amazon SQS (+ Dead Letter Queue)
- Amazon Kinesis
- AWS Lambda
- AWS Step Functions
- AWS Systems Manager Automation
- Amazon CloudWatch
- AWS X-Ray

---

## Architecture

```mermaid
flowchart TD
    A[AWS Config<br/>restricted-ssh rule] -->|Non-compliant event| B[EventBridge<br/>ConfigNonCompliantRule]

    B -->|Fan-out| C[Step Functions<br/>CapstoneAutoRemediation]
    B -->|Fan-out| D[SQS<br/>capstone-audit-queue + DLQ]
    B -->|Fan-out| E[Kinesis<br/>capstone-event-stream]

    C --> F[Lambda Evaluator<br/>CapstoneEvaluator]
    F -->|remediate = true| G[SSM Automation<br/>AWS-DisablePublicAccessForSecurityGroup]
    G --> H[Security Group Remediated]

    F -.->|Tracing| I[AWS X-Ray]
    C -.->|Logs & Metrics| J[CloudWatch]