import logging
from datetime import datetime, timedelta

from airflow.decorators import dag
from airflow.operators.bash import BashOperator
from airflow.utils.email import send_email

logger = logging.getLogger(__name__)

PROJECT_ROOT = "/opt/airflow/cdebite-data-platform"
DBT_DIR = f"{PROJECT_ROOT}/dbt_cdebite"


def custom_failure_alert(context):
    ti = context["task_instance"]
    dag_id = context["dag"].dag_id
    run_id = context["run_id"]
    exception = context.get("exception", "Unknown error")
    log_url = ti.log_url

    subject = f"[CDEBite Pipeline ALERT] {dag_id} -> {ti.task_id} FAILED"
    html_content = f"""
    <h3>CDEBite Data Pipeline Failure Alert</h3>
    <p>A task in the production pipeline failed after exhausting retries.</p>
    <ul>
        <li><b>DAG:</b> {dag_id}</li>
        <li><b>Task:</b> {ti.task_id}</li>
        <li><b>Run ID:</b> {run_id}</li>
        <li><b>Attempt:</b> {ti.try_number - 1}</li>
        <li><b>Error:</b> <code>{exception}</code></li>
    </ul>
    <p><a href="{log_url}">View Task Logs in Airflow UI</a></p>
    """

    send_email(
        to=["nmajuuche@gmail.com"],
        subject=subject,
        html_content=html_content,
    )

def notify_success(context):
    dag_id = context["dag"].dag_id
    run_id = context["run_id"]
    logger.info(f"[OK] DAG SUCCEEDED | dag={dag_id} | run_id={run_id}")


default_args = {
    "owner": "cdebite",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
    "on_failure_callback": custom_failure_alert,
    "on_success_callback": notify_success,
    "email_on_failure": False,
    "email": ["nmajuuche@gmail.com"],
    "email_on_retry": False,
}


@dag(
    dag_id="cdebite_end_to_end_pipeline",
    default_args=default_args,
    description="Extract (GSheets/Telemetry/Supabase -> S3) -> Load Databricks Bronze -> dbt build",
    schedule="0 6 * * *",  # Daily at 06:00 UTC
    start_date=datetime(2026, 12, 1),
    catchup=False,
    tags=["cdebite", "databricks", "dbt"],
)
def cdebite_pipeline():

    extract_gsheets = BashOperator(
        task_id="extract_gsheets_to_s3",
        bash_command=f"cd {PROJECT_ROOT} && python -m source.extractors.gsheets_extractor",
    )

    extract_telemetry = BashOperator(
        task_id="extract_s3_telemetry",
        bash_command=f"cd {PROJECT_ROOT} && python -m source.extractors.s3_telemetry_extractor",
    )

    extract_supabase = BashOperator(
        task_id="extract_supabase_to_s3",
        bash_command=f"cd {PROJECT_ROOT} && python -m source.extractors.supabase_extractor",
    )

    load_databricks_bronze = BashOperator(
        task_id="load_s3_to_databricks_bronze",
        bash_command=f"cd {PROJECT_ROOT} && python -m source.loaders.s3_to_databricks",
    )

    dbt_build = BashOperator(
        task_id="dbt_build_silver_gold",
        bash_command=f"cd {PROJECT_ROOT} && python -m source.runners.run_dbt",
    )

    [extract_gsheets, extract_telemetry, extract_supabase] >> load_databricks_bronze >> dbt_build


dag_object = cdebite_pipeline()