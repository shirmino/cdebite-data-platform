import json

import boto3

REGION = "eu-central-1"


def get_ssm_client():
    return boto3.client("ssm", region_name=REGION)


def get_parameter(name: str, decrypt: bool = True) -> str:
    ssm = get_ssm_client()
    response = ssm.get_parameter(Name=name, WithDecryption=decrypt)
    return response["Parameter"]["Value"]


def get_json_parameter(name: str, decrypt: bool = True) -> dict:
    return json.loads(get_parameter(name, decrypt=decrypt))