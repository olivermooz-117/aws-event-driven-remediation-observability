import json
import os
import logging

logger = logging.getLogger()
logger.setLevel(logging.INFO)


def lambda_handler(event, context):
    """
    Evaluator Lambda for the event-driven auto-remediation pipeline.

    Receives an AWS Config compliance-change event (via Step Functions) and
    decides whether the resource needs remediation. Returns a structured
    result that Step Functions uses to branch to the remediation state.
    """
    logger.info("Event received: %s", json.dumps(event))

    # Unwrap Step Functions input if the raw Config event is nested under "detail"
    detail = event.get("detail", event)

    compliance_type = detail.get("newEvaluationResult", {}).get(
        "complianceType"
    ) or detail.get("complianceType")

    resource_id = (
        detail.get("resourceId")
        or detail.get("newEvaluationResult", {}).get("resourceId")
        or "unknown-resource"
    )

    logger.info(
        "Parsed event -> complianceType=%s resourceId=%s",
        compliance_type,
        resource_id,
    )

    if compliance_type and compliance_type.upper() == "NON_COMPLIANT":
        result = {
            "status": "NON_COMPLIANT_RESOURCE_DETECTED",
            "resourceId": resource_id,
            "complianceType": compliance_type,
            "remediate": True,
        }
    else:
        result = {
            "status": "COMPLIANT_OR_UNKNOWN",
            "resourceId": resource_id,
            "complianceType": compliance_type,
            "remediate": False,
        }

    logger.info("Returning: %s", json.dumps(result))
    return result