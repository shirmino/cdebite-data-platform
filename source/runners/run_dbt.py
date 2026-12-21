import os
import subprocess
import sys

from source.extractors.aws_ssm import get_parameter

DBT_PROJECT_DIR = "/opt/airflow/cdebite-data-platform/dbt_cdebite"


def run_dbt_build():
    env = os.environ.copy()

    # Ensure no leftover PAT conflicts with OAuth Service Principal
    env.pop("DATABRICKS_TOKEN", None)

    env["DATABRICKS_HOST"] = get_parameter(
        "/cdebite/prod/databricks/host", decrypt=False
    ).rstrip("/")
    env["DATABRICKS_HTTP_PATH"] = get_parameter(
        "/cdebite/prod/databricks/http_path", decrypt=False
    )
    env["DATABRICKS_CLIENT_ID"] = get_parameter(
        "/cdebite/ucheprod/databricks/client_id", decrypt=True
    )
    env["DATABRICKS_CLIENT_SECRET"] = get_parameter(
        "/cdebite/ucheprod/databricks/client_secret", decrypt=True
    )

    result = subprocess.run(
        ["dbt", "build"],
        cwd=DBT_PROJECT_DIR,
        env=env,
        check=False,
    )
    sys.exit(result.returncode)


if __name__ == "__main__":
    run_dbt_build()