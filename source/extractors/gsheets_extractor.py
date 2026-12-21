from datetime import datetime, timezone
import io
import boto3
import gspread
import pandas as pd

from source.extractors.aws_ssm import REGION, get_json_parameter, get_parameter

S3_CLIENT = boto3.client("s3", region_name=REGION)


def extract_gsheets_to_s3(ingest_date: str | None = None):
    ingest_ts = datetime.now(timezone.utc)
    ingest_date = ingest_date or ingest_ts.strftime("%Y-%m-%d")

    sa_creds = get_json_parameter("/cdebite/prod/google/service_account_json", decrypt=True)
    sheet_ids = get_json_parameter("/cdebite/prod/google/spreadsheet_ids", decrypt=False)
    raw_bucket = get_parameter("/cdebite/prod/s3/raw_lake_bucket", decrypt=False)

    gc = gspread.service_account_from_dict(sa_creds)

    for sheet_name, spreadsheet_id in sheet_ids.items():
        ws = gc.open_by_key(spreadsheet_id).sheet1
        rows = ws.get_all_values()
        if not rows:
            print(f"[SKIP] {sheet_name} is empty")
            continue

        # Keep raw headers & string values intact for dbt Silver cleaning
        headers = rows[0]
        df = pd.DataFrame(rows[1:], columns=headers).astype(str)
        df["_ingested_at"] = ingest_ts.isoformat()
        df["_source_sheet"] = sheet_name

        buffer = io.BytesIO()
        df.to_parquet(
            buffer,
            index=False,
            engine="pyarrow",
            coerce_timestamps="us",
            allow_truncated_timestamps=True,
        )
        buffer.seek(0)

        s3_key = f"raw/gsheets/{sheet_name}/ingest_date={ingest_date}/{sheet_name}.parquet"
        S3_CLIENT.put_object(Bucket=raw_bucket, Key=s3_key, Body=buffer.getvalue())
        print(f"[OK] {sheet_name}: {len(df)} rows -> s3://{raw_bucket}/{s3_key}")


if __name__ == "__main__":
    extract_gsheets_to_s3()