import json
import logging

logger = logging.getLogger()
logger.setLevel(logging.INFO)


def lambda_handler(event, context):
    """Evaluate an AWS Config event before requesting remediation."""

    logger.info("Event received: %s", json.dumps(event))

    detail = event.get("detail", event)

    evaluation = detail.get("newEvaluationResult", {})
    qualifier = (
        evaluation.get("evaluationResultIdentifier", {})
        .get("evaluationResultQualifier", {})
    )

    compliance_type = (
        evaluation.get("complianceType")
        or detail.get("complianceType")
    )

    resource_id = (
        detail.get("resourceId")
        or qualifier.get("resourceId")
        or evaluation.get("resourceId")
    )

    resource_type = (
        detail.get("resourceType")
        or qualifier.get("resourceType")
    )

    is_non_compliant = (
        isinstance(compliance_type, str)
        and compliance_type.upper() == "NON_COMPLIANT"
    )

    is_security_group = resource_type == "AWS::EC2::SecurityGroup"
    has_resource_id = bool(resource_id)

    remediate = (
        is_non_compliant
        and is_security_group
        and has_resource_id
    )

    if remediate:
        status = "NON_COMPLIANT_SECURITY_GROUP_DETECTED"
    elif is_non_compliant and not is_security_group:
        status = "NON_COMPLIANT_RESOURCE_NOT_SUPPORTED"
    elif is_non_compliant and not has_resource_id:
        status = "MISSING_RESOURCE_IDENTIFIER"
    else:
        status = "COMPLIANT_OR_UNKNOWN"

    result = {
        "status": status,
        "resourceId": resource_id or "unknown-resource",
        "resourceType": resource_type,
        "complianceType": compliance_type,
        "remediate": remediate,
    }

    logger.info("Returning: %s", json.dumps(result))
    return result
