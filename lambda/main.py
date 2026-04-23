import json
import os
import time
from typing import Dict, List
import boto3
import requests


def load_env():
    """Load environment variables from .env file"""

    try:
        with open(".env", "r") as f:
            for line in f:
                if line.strip() and not line.startswith("#"):
                    key, value = line.strip().split("=", 1)
                    os.environ[key] = value
    except FileNotFoundError:
        print(
            "Warning: .env file not found. Please set environment variables directly."
        )


def get_defectdojo_findings(url: str, token: str, product_name: str, engagement_tag: str) -> List[Dict]:
    """Get findings from DefectDojo"""

    headers = {"Authorization": f"Token {token}"}
    response = requests.get(f"{url}/api/v2/findings/?limit=100&offset=100,product_name={product_name}&severity=High&test__engagement__tags={engagement_tag}", headers=headers)
    response.raise_for_status()
    print(response.json()["count"])
    return response.json()["results"]


def extract_cwes(finding: Dict) -> List[str]:
    """Extract CWE from fields"""

    # Get directly from CWE field
    cwe_field = finding.get("cwe", "")
    if cwe_field:
        return [str(cwe_field)]

    return []


def get_threat_intelligence_cwe_api(cwes: List[str], api_url: str) -> Dict:
    """Get CWE threat intelligence from external API"""

    threat_data = {}
    for cwe in cwes:
        try:
            # Call CIRCL CWE API
            endpoint = f"{api_url}/cwe/{cwe}"
            try:
                response = requests.get(endpoint, timeout=5)
                if response.status_code == 200:
                    threat_data[cwe] = response.json()
            except:
                continue

        except Exception as e:
            print(f"Failed to get CWE threat intel for {cwe}: {e}")

    return threat_data


def evaluate_risk_with_bedrock(client, finding: Dict) -> Dict:
    """Risk assessment with ASVS integration using Bedrock"""

    prompt = f"""
    Please re-evaluate the following security finding based on OWASP ASVS:

    Title: {finding.get('title', '')}
    Description: {finding.get('description', '')}
    Current Severity: {finding.get('severity', '')}
    Threat Intelligence: {json.dumps(finding.get('threat_intel', {}), indent=2)}

    Analyze this security finding and dynamically determine the appropriate OWASP ASVS category and requirements.

    Please respond in JSON format:
    {{
        "new_severity": "Critical|High|Medium|Low|Info",
        "risk_score": 1-10,
        "asvs_category": "Appropriate OWASP ASVS category (e.g., V5, V2, V4)",
        "asvs_requirement": "Appropriate OWASP ASVS requirement (e.g., V5.3.4, V2.1.1)",
        "asvs_level": 1,
        "reasoning": "Assessment reasoning based on OWASP ASVS",
        "recommended_actions": ["Recommended action 1 for ASVS compliance", "Recommended action 2"]
    }}
    """

    body = json.dumps(
        {
            "anthropic_version": "bedrock-2023-05-31",
            "max_tokens": 400,
            "messages": [{"role": "user", "content": prompt}],
        }
    )

    # Bedrock call with retry functionality
    for attempt in range(3):
        try:
            if attempt > 0:
                wait_time = 10 * attempt  # Extend wait time: 10s, 20s
                print(f"  Retry {attempt+1}/3 (waiting: {wait_time}s)")
                time.sleep(wait_time)

            # print ("apac.anthropic.claude-sonnet-4-20250514-v1:0")

            response = client.invoke_model(
                modelId="apac.anthropic.claude-sonnet-4-20250514-v1:0", body=body
            )
            break  # Exit loop on success

        except Exception as e:
            if "ThrottlingException" in str(e) and attempt < 2:
                print(f"  Throttling error, retrying...")
                continue
            else:
                raise e

    try:
        response_body = response["body"].read()
        result = json.loads(response_body)
        ai_response = result["content"][0]["text"]

        # Remove markdown code blocks
        if ai_response.startswith("```json"):
            ai_response = ai_response[7:]  # Remove '```json'
        if ai_response.endswith("```"):
            ai_response = ai_response[:-3]  # Remove '```'
        ai_response = ai_response.strip()

        return json.loads(ai_response)

    except json.JSONDecodeError as e:
        print(f"  JSON parsing error: {e}")
        # Return fallback assessment
        return {
            "new_severity": "unchanged",
            "risk_score": "N/A",
            "asvs_category": "Error",
            "asvs_requirement": "Manual Review Required",
            "asvs_level": "N/A",
            "reasoning": "AI evaluation failed due to JSON parsing error",
            "recommended_actions": [
                "Perform manual risk assessment",
                "Consult security experts",
            ],
        }

    except Exception as e:
        print(f"  Bedrock call error: {e}")
        return {
            "new_severity": "unchanged",
            "risk_score": "N/A",
            "asvs_category": "Error",
            "asvs_requirement": "Manual Review Required",
            "asvs_level": "N/A",
            "reasoning": f"AI evaluation failed: {str(e)}",
            "recommended_actions": [
                "Perform manual risk assessment",
                "Contact system administrator",
            ],
        }


def update_defectdojo_finding(url: str, token: str, finding_id: int, assessment: Dict):
    """Update DefectDojo finding"""

    headers = {"Authorization": f"Token {token}", "Content-Type": "application/json"}

    # Add Notes (including ASVS info and risk score)
    risk_score = assessment.get("risk_score", "N/A")
    severity = assessment.get("new_severity", "N/A")

    assessment_info = f"AI Risk Assessment:\n{assessment['reasoning']}"
    actions_info = f"\n\nRecommended Actions:\n" + "\n".join(
        f"- {action}" for action in assessment["recommended_actions"]
    )
    risk_info = f"\n\nAI Risk Assessment:\n- Severity: {severity}\n- Risk Score: {risk_score}/10"
    asvs_info = f"\n\nOWASP ASVS:\n- Category: {assessment.get('asvs_category', 'N/A')}\n- Requirement: {assessment.get('asvs_requirement', 'N/A')}\n- Level: {assessment.get('asvs_level', 'N/A')}"

    notes_data = {"entry": assessment_info + actions_info + risk_info + asvs_info}

    requests.post(
        f"{url}/api/v2/findings/{finding_id}/notes/", headers=headers, json=notes_data
    )

    # Update severity (if needed)
    if assessment.get("new_severity") and assessment["new_severity"] != "unchanged":
        update_data = {"severity": assessment["new_severity"]}
        requests.patch(
            f"{url}/api/v2/findings/{finding_id}/", headers=headers, json=update_data
        )


def main(defectdojo_product_name: str, defectdojo_engagement_tag: str):
    """Main processing"""

    # Load environment variables from .env file
    load_env()

    # Check required environment variables
    required_vars = ["DEFECTDOJO_URL", "DEFECTDOJO_TOKEN"]
    missing_vars = [var for var in required_vars if not os.environ.get(var)]

    if missing_vars:
        print(
            f"Error: The following environment variables are not set: {', '.join(missing_vars)}"
        )
        print("1. Create .env file: cp .env.example .env")
        print("2. Edit .env file with actual values")
        return

    print(f"DefectDojo URL: {os.environ.get('DEFECTDOJO_URL')}")
    print("Starting execution...")

    # Get environment variables
    defectdojo_url = os.environ["DEFECTDOJO_URL"]
    defectdojo_token = os.environ["DEFECTDOJO_TOKEN"]

    try:
        # 1. Get findings from DefectDojo
        findings = get_defectdojo_findings(defectdojo_url, defectdojo_token, defectdojo_product_name, defectdojo_engagement_tag)
        print(f"Retrieved findings: {len(findings)}")
        return

        # 2. Process security findings
        processed_findings = []
        for i, finding in enumerate(findings):  # Process first 5 findings (for testing)
            finding_id = finding.get("id", f"{i+1}")
            print(f"Finding {finding_id}: {finding.get('title', 'No Title')}")

            # Extract CWE
            cwes = extract_cwes(finding)
            print(f"  Extracted CWE: {cwes}")

            # Get threat intelligence if CWE exists
            threat_data = {}
            if cwes:
                threat_data.update(
                    get_threat_intelligence_cwe_api(cwes, "https://cve.circl.lu/api")
                )

            if threat_data:
                print(f"  Threat intelligence: {len(threat_data)} retrieved")
            else:
                print(f"  Threat intelligence: none retrieved")
            finding["threat_intel"] = threat_data

            processed_findings.append(finding)
        
        # 3. Risk re-evaluation with Bedrock (Claude)
        bedrock_client = boto3.client("bedrock-runtime")

        for i, finding in enumerate(processed_findings[:5]):
            finding_id = finding.get("id", f"{i+1}")
            print(f"Evaluating with Bedrock: Finding {finding_id}")

            # Wait to avoid rate limiting
            if i > 0:
                time.sleep(5)  # Wait 5 seconds

            # Measure response time
            start_time = time.time()
            risk_assessment = evaluate_risk_with_bedrock(bedrock_client, finding)
            response_time = time.time() - start_time

            print(
                f"  Assessment result: {risk_assessment.get('new_severity', 'N/A')} (Score: {risk_assessment.get('risk_score', 'N/A')}) - {response_time:.2f}s"
            )

            # 4. Post Notes to DefectDojo or update severity
            update_defectdojo_finding(
                defectdojo_url, defectdojo_token, finding["id"], risk_assessment
            )

        print(f"Processed findings: {len(processed_findings)}")
        print("Execution completed")

    except Exception as e:
        print(f"Error: {str(e)}")

def lambda_handler(event, context):
    defectdojo_product_name = event['detail']['defectdojo_product_name']
    defectdojo_engagement_tag = event['detail']['defectdojo_engagement_tag']
    return main(defectdojo_product_name, defectdojo_engagement_tag)