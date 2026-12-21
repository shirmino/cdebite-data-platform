from datetime import datetime, timezone
import io
import boto3
import pyarrow as pa
import pyarrow.parquet as pq
from source.extractors.aws_ssm import REGION, get_parameter

S3_CLIENT = boto3.client("s3", region_name=REGION)
ENTITIES = ["app_events", "driver_gps_pings"]


def extract_s3_telemetry(lookback_prefix: str = ""):
    ingest_ts = datetime.now(timezone.utc).isoformat()
    source_bucket = get_parameter("/cdebite/prod/s3/source_telemetry_bucket", decrypt=False)
    raw_bucket = get_parameter("/cdebite/prod/s3/raw_lake_bucket", decrypt=False)

    paginator = S3_CLIENT.get_paginator("list_objects_v2")

    for entity in ENTITIES:
        prefix = f"cdebite/{entity}/{lookback_prefix}"
        count = 0
        for page in paginator.paginate(Bucket=source_bucket, Prefix=prefix):
            for obj in page.get("Contents", []):
                key = obj["Key"]
                if not key.endswith(".parquet"):
                    continue

                raw_bytes = S3_CLIENT.get_object(Bucket=source_bucket, Key=key)["Body"].read()
                table = pq.read_table(io.BytesIO(raw_bytes))

                # Append ingestion metadata columns
                n_rows = table.num_rows
                table = table.append_column("_ingested_at", pa.array([ingest_ts] * n_rows))
                table = table.append_column("_source_key", pa.array([key] * n_rows))

                out_buf = io.BytesIO()
                pq.write_table(table, out_buf)
                out_buf.seek(0)

                dest_key = f"raw/s3_telemetry/{key.removeprefix('cdebite/')}"
                S3_CLIENT.put_object(Bucket=raw_bucket, Key=dest_key, Body=out_buf.getvalue())
                count += 1
        print(f"[OK] {entity}: copied {count} Parquet file(s) -> s3://{raw_bucket}/raw/s3_telemetry/{entity}/")


if __name__ == "__main__":
    extract_s3_telemetry()