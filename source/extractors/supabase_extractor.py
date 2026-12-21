from datetime import datetime, timezone
import io
from urllib.parse import quote_plus
import uuid
import boto3
import pandas as pd
from sqlalchemy import create_engine, text

from source.extractors.aws_ssm import REGION, get_json_parameter, get_parameter

S3_CLIENT = boto3.client("s3", region_name=REGION)

SCHEMA = "cde_capstone_project"
# Map exact Supabase table names to their incremental watermark column
TABLES = {
    "users": "updated_at",
    "restaurants": "updated_at",
    "orders": "updated_at",
    "order_items": "created_at",
    "payments": "updated_at",
    "couriers": "created_at",
}


def get_supabase_engine():
    creds = get_json_parameter("/production/supabase/database/credentials", decrypt=True)
    username = quote_plus(creds["username"])
    password = quote_plus(creds["password"])
    host = creds["host"]
    database = creds["database_name"]
    port = creds.get("port", 5432)

    url = f"postgresql+psycopg2://{username}:{password}@{host}:{port}/{database}?sslmode=require"
    return create_engine(url)


def extract_supabase_to_s3(since_ts: str | None = None, ingest_date: str | None = None):
    ingest_ts = datetime.now(timezone.utc)
    ingest_date = ingest_date or ingest_ts.strftime("%Y-%m-%d")
    raw_bucket = get_parameter("/cdebite/prod/s3/raw_lake_bucket", decrypt=False)

    engine = get_supabase_engine()

    with engine.connect() as conn:
        for table_name, watermark_col in TABLES.items():
            if since_ts:
                query = text(
                    f"SELECT * FROM {SCHEMA}.{table_name} WHERE {watermark_col} >= :since_ts"
                )
                df = pd.read_sql(query, conn, params={"since_ts": since_ts})
            else:
                query = text(f"SELECT * FROM {SCHEMA}.{table_name}")
                df = pd.read_sql(query, conn)

            for col in df.columns:
                if df[col].dtype == "object":
                    df[col] = df[col].apply(
                        lambda x: str(x) if isinstance(x, uuid.UUID) else x
                    )

            df["_ingested_at"] = ingest_ts.isoformat()
            df["_source_table"] = table_name

            buffer = io.BytesIO()
            df.to_parquet(
                buffer,
                index=False,
                engine="pyarrow",
                coerce_timestamps="us",
                allow_truncated_timestamps=True,
            )
            buffer.seek(0)

            s3_key = f"raw/supabase/{table_name.lower()}/ingest_date={ingest_date}/{table_name.lower()}.parquet"
            S3_CLIENT.put_object(Bucket=raw_bucket, Key=s3_key, Body=buffer.getvalue())
            print(f"[OK] {table_name}: {len(df)} rows -> s3://{raw_bucket}/{s3_key}")


if __name__ == "__main__":
    extract_supabase_to_s3()