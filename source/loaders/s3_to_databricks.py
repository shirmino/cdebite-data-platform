import io
import boto3
import pyarrow as pa
import pyarrow.parquet as pq
from databricks.sdk import WorkspaceClient
from databricks.sdk.core import Config, oauth_service_principal
from databricks import sql

from source.extractors.aws_ssm import REGION, get_parameter

S3_CLIENT = boto3.client("s3", region_name=REGION)

VOLUME_ROOT = "/Volumes/cdebite/bronze/raw_landing"

# Maps each target Bronze table name -> its S3 raw prefix
TABLES = {
    # Supabase (6 tables)
    "users": "raw/supabase/users/",
    "restaurants": "raw/supabase/restaurants/",
    "orders": "raw/supabase/orders/",
    "order_items": "raw/supabase/order_items/",
    "payments": "raw/supabase/payments/",
    "couriers": "raw/supabase/couriers/",
    # Google Sheets (4 trackers)
    "restuarant_commission_contracts": "raw/gsheets/restuarant_commission_contracts/",
    "courier_shifts_incentives": "raw/gsheets/courier_shifts_incentives/",
    "support_refunds_disputes": "raw/gsheets/support_refunds_disputes/",
    "marketing_campaigns_promos": "raw/gsheets/marketing_campaigns_promos/",
    # S3 Telemetry (2 datasets)
    "app_events": "raw/s3_telemetry/app_events/",
    "driver_gps_pings": "raw/s3_telemetry/driver_gps_pings/",
}


def sanitize_parquet_timestamps(body: bytes) -> bytes:
    """Rewrites TIMESTAMP(NANOS) columns to TIMESTAMP(MICROS) for Databricks SQL compatibility."""
    table = pq.read_table(io.BytesIO(body))
    needs_rewrite = any(
        pa.types.is_timestamp(field.type) and field.type.unit == "ns"
        for field in table.schema
    )
    if not needs_rewrite:
        return body

    new_fields = [
        field.with_type(pa.timestamp("us", tz=field.type.tz))
        if (pa.types.is_timestamp(field.type) and field.type.unit == "ns")
        else field
        for field in table.schema
    ]
    new_table = table.cast(pa.schema(new_fields), safe=False)

    out_buf = io.BytesIO()
    pq.write_table(
        new_table,
        out_buf,
        coerce_timestamps="us",
        allow_truncated_timestamps=True,
    )
    return out_buf.getvalue()


def upload_s3_prefix_to_volume(w: WorkspaceClient, bucket: str, prefix: str):
    """Streams every .parquet file under an S3 prefix into the Databricks Volume."""
    paginator = S3_CLIENT.get_paginator("list_objects_v2")
    uploaded = 0

    for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
        for obj in page.get("Contents", []):
            key = obj["Key"]
            if not key.endswith(".parquet"):
                continue

            raw_body = S3_CLIENT.get_object(Bucket=bucket, Key=key)["Body"].read()
            clean_body = sanitize_parquet_timestamps(raw_body)

            rel_path = key.removeprefix("raw/")
            volume_path = f"{VOLUME_ROOT}/{rel_path}"

            w.files.upload(volume_path, io.BytesIO(clean_body), overwrite=True)
            uploaded += 1

    return uploaded


def load_bronze_tables():
    raw_bucket = get_parameter("/cdebite/prod/s3/raw_lake_bucket", decrypt=False)
    host = get_parameter("/cdebite/prod/databricks/host", decrypt=False).rstrip("/")
    http_path = get_parameter("/cdebite/prod/databricks/http_path", decrypt=False)
    client_id = get_parameter("/cdebite/ucheprod/databricks/client_id", decrypt=True)
    client_secret = get_parameter("/cdebite/ucheprod/databricks/client_secret", decrypt=True)

    server_hostname = host.removeprefix("https://").removeprefix("http://")

    # Shared OAuth Service Principal config for both SDK and SQL connector
    cfg = Config(
        host=host,
        client_id=client_id,
        client_secret=client_secret,
    )

    def credential_provider():
        return oauth_service_principal(cfg)

    # 1. Upload Parquet files from S3 -> Databricks Volume
    w = WorkspaceClient(config=cfg)
    for table_name, prefix in TABLES.items():
        count = upload_s3_prefix_to_volume(w, raw_bucket, prefix)
        print(f"[UPLOAD] {table_name}: synced {count} file(s) to Volume")

    # 2. Run idempotent COPY INTO for every Bronze table
    with sql.connect(
        server_hostname=server_hostname,
        http_path=http_path,
        credentials_provider=credential_provider,
    ) as conn:
        with conn.cursor() as cursor:
            for table_name, prefix in TABLES.items():
                rel_dir = prefix.removeprefix("raw/")
                volume_dir = f"{VOLUME_ROOT}/{rel_dir}"

                print(f"[COPY INTO] starting cdebite.bronze.{table_name}...")
                cursor.execute(f"CREATE TABLE IF NOT EXISTS cdebite.bronze.{table_name}")
                cursor.execute(f"""
                    COPY INTO cdebite.bronze.{table_name}
                    FROM '{volume_dir}'
                    FILEFORMAT = PARQUET
                    FORMAT_OPTIONS ('mergeSchema' = 'true')
                    COPY_OPTIONS ('mergeSchema' = 'true')
                """)
                print(f"[COPY INTO] cdebite.bronze.{table_name} loaded")


if __name__ == "__main__":
    load_bronze_tables()