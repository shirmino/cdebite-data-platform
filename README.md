# CDEBite | End-to-End Data Platform

![Python](https://img.shields.io/badge/Python-3.12-blue) ![AWS](https://img.shields.io/badge/AWS-S3%20%7C%20SSM-orange) ![Databricks](https://img.shields.io/badge/Databricks-Lakehouse-red) ![Airflow](https://img.shields.io/badge/Airflow-2.10-teal) ![dbt](https://img.shields.io/badge/dbt-20%20models-orange) ![Terraform](https://img.shields.io/badge/IaC-Terraform-purple) ![Docker](https://img.shields.io/badge/Docker-Containerized-blue)

A production-oriented, multi-source data engineering platform for **CDEBite**, an on-demand food delivery business headquartered in Lisbon, Portugal. The platform consolidates transactional, telemetry and operational data into a governed Databricks Lakehouse, enabling reliable analytics through automated ingestion, dimensional modeling, data quality testing and reproducible deployment.

**Role:** Consulting Data Engineer | **AWS region:** Frankfurt (`eu-central-1`)

| Source systems | Source entities | dbt models | Passing data tests (reported) |
|---:|---:|---:|---:|
| 3 | 12 | 20 | 98 |

**Repository:** [GitHub](https://github.com/shirmino/cdebite-data-platform) · **Container:** [Docker Hub](https://hub.docker.com/r/uchenmaju/cdebite-data-platform)

## Business context

CDEBite connects customers, restaurants and couriers across Lisbon, Porto, Braga and Coimbra. Its operational data was distributed across disconnected systems, limiting the ability to reconcile transactions and evaluate business performance.

| Business challenge | Platform response |
|---|---|
| Unclear order profitability | Integrate orders, payments, commission contracts, promotions, courier incentives and refunds to support margin analysis. |
| Unexplained delivery delays | Consolidate order lifecycle timestamps, courier activity and telemetry to investigate delivery performance. |
| Limited marketing visibility | Bring campaign trackers and application events into the same analytical environment to support conversion and promotion analysis. |
| Data reliability and reconciliation | Standardize inconsistent fields, address duplicate records and enforce automated data tests. |

The objective is to provide a consistent, traceable foundation for operational reporting and business decisions rather than relying on manually reconciled spreadsheets.

## Solution architecture

The platform implements an ELT-oriented Medallion architecture. Python handles extraction and raw landing; Databricks and dbt perform warehouse loading and business transformations. Airflow coordinates execution across the entire pipeline.

```mermaid
flowchart TD
    A[Supabase PostgreSQL: 6 tables] --> E[Python extractors]
    B[AWS S3 telemetry: 2 entities] --> E
    C[Google Sheets: 4 trackers] --> E
    E --> R[AWS S3 raw lake: Parquet]
    R --> V[Unity Catalog Volume]
    V --> BR[Bronze: 12 raw Delta tables]
    BR --> ST[Silver: 12 staging views]
    ST --> IN[Silver: 3 intermediate views]
    ST --> G[Gold: 5 dimensional tables]
    IN --> G
    G --> BI[SQL analytics / BI / ML consumers]
    AF[Apache Airflow] -. orchestrates .-> E
    AF -. orchestrates .-> V
    AF -. dbt build .-> ST
    S[AWS SSM Parameter Store] -. runtime credentials .-> E
    S -. OAuth configuration .-> V
    S -. OAuth configuration .-> ST
    T[Terraform] -. provisions .-> R
    CI[GitHub Actions] --> D[Docker Hub image]
    D -. runtime package .-> AF
```

## Technology stack

| Technology | Why it was selected |
|---|---|
| Python (boto3, pandas, PyArrow, SQLAlchemy, gspread) | Flexible multi-source extraction and Parquet serialization |
| AWS S3 | Durable raw storage and remote Terraform state |
| Databricks, Delta Lake, Unity Catalog | Centralized, governed analytical storage |
| dbt | SQL transformations, dimensional modeling and automated tests |
| Apache Airflow | Scheduling, dependencies, retries and monitoring |
| AWS SSM Parameter Store | Centralized runtime credentials |
| Terraform | Reproducible AWS infrastructure |
| Docker / Docker Compose | Portable runtime and local orchestration environment |
| GitHub Actions / Ruff | Automated validation and container publishing |

## Data sources

| Source | Entities | Extraction method |
|---|---|---|
| Supabase PostgreSQL | `users`, `restaurants`, `orders`, `order_items`, `payments`, `couriers` | SQLAlchemy queries |
| AWS S3 telemetry | `app_events`, `driver_gps_pings` | boto3 and PyArrow |
| Google Sheets | `restuarant_commission_contracts`, `courier_shifts_incentives`, `support_refunds_disputes`, `marketing_campaigns_promos` | Service account and gspread |

The restaurant contracts source retains the original source spelling where required by the configuration. All four spreadsheets must be native Google Sheets and shared with the service account.

## Ingestion and dimensional modeling

Python extractors land source data in S3 as Parquet with ingestion metadata such as `_ingested_at`. Transactional and spreadsheet snapshots are partitioned by ingestion date; telemetry retains source-relative partition paths. The loader transfers files to a Unity Catalog Volume and uses `COPY INTO` to populate Bronze tables.

| Layer | Namespace | Materialization | Purpose |
|---|---|---|---|
| Bronze | `cdebite.bronze` | 12 raw tables | Preserve ingested source records |
| Silver staging | `cdebite.silver` | 12 dbt views | Cleaning, typing and standardization |
| Silver intermediate | `cdebite.silver` | 3 dbt views | Deduplication and business enrichment |
| Gold | `cdebite.gold` | 5 dbt tables | Analytics-ready dimensional marts |

The 20 dbt models comprise the 15 Silver views and 5 Gold tables; Bronze ingestion is handled by the Python loader, not counted as dbt models.

| Model | Type | Intended grain / purpose |
|---|---|---|
| `dim_users` | Dimension | One row per user; customer context |
| `dim_restaurants` | Dimension | One row per restaurant; merchant context |
| `dim_couriers` | Dimension | One row per courier; delivery workforce context |
| `fct_orders` | Fact | One row per order; order economics and delivery performance |
| `fct_courier_shifts` | Fact | One row per courier shift; workforce activity and incentives |

Silver models standardize column names, emails, timestamps and data types, handle duplicates and enrich records through joins. Gold models support order profitability, delivery performance and courier incentive analysis. Marketing and app-event data provide a foundation for further funnel analysis.

## Orchestration and data quality

Airflow DAG: `cdebite_end_to_end_pipeline` (daily at 06:00 UTC).

The three extraction tasks feed Bronze loading, followed by `dbt build` for Silver and Gold transformations and tests.

- **Retries:** two retries with a two-minute delay.
- **Alerts:** custom SMTP failure callback with task details and log links.
- **Idempotency:** file-level `COPY INTO` tracking and downstream deduplication. Repeat-run checks reported stable row counts for the same execution date.
- **Incremental processing:** optional extraction watermark and telemetry lookback support targeted processing; automated persistent watermark management has not been verified.
- **Data quality:** uniqueness, not-null, accepted-values and custom business-rule tests.

| Reported validation | Result |
|---|---:|
| dbt models | 20 |
| Passing data tests | 98 |
| Total passing nodes | 118 |
| Errors / warnings | 0 / 0 |
| Gold order fact rows | 15,500 |
| Gold courier shift fact rows | 3,472 |

## Infrastructure and security

Terraform provisions AWS S3 storage and the S3 remote state backend in `eu-central-1`. The bootstrap stack creates the backend before the main stack is initialized. Databricks workspace, warehouse and Unity Catalog access must be configured separately where not managed by the Terraform stack.

Credentials for Supabase, Google Sheets and Databricks OAuth are retrieved from AWS SSM at runtime. Docker Hub credentials are stored in GitHub Actions secrets. Never commit `.env`, service account keys, sensitive `terraform.tfvars` or state files, or include them in Docker images. Restrict access to Terraform state because it may contain secrets.

## Repository structure

```text
cdebite-data-platform/
├── .github/workflows/ci-cd.yml
├── dags/
│   └── cdebite_pipeline.py
├── dbt_cdebite/
│   ├── models/
│   │   ├── staging/
│   │   ├── intermediate/
│   │   └── marts/
│   ├── tests/
│   └── dbt_project.yml
├── infra/
│   ├── bootstrap/
│   ├── main.tf
│   ├── variables.tf
│   ├── output.tf
│   └── terraform.tfvars       # Local only if sensitive
├── source/
│   ├── extractors/
│   │   ├── aws_ssm.py
│   │   ├── supabase_extractor.py
│   │   ├── s3_telemetry_extractor.py
│   │   └── gsheets_extractor.py
│   ├── loaders/s3_to_databricks.py
│   └── runners/run_dbt.py
├── .dockerignore
├── .gitignore
├── Dockerfile
├── docker-compose.yml
├── requirements.txt
├── requirements-airflow.txt
└── README.md
```

## CI/CD and containerization

The workflow `.github/workflows/ci-cd.yml` runs Ruff linting and Terraform formatting/validation, then builds and publishes the Docker image on successful main-branch CI. The image packages Python modules, Airflow DAGs and the dbt project.

Registry: [Docker Hub](https://hub.docker.com/r/uchenmaju/cdebite-data-platform). Check the [latest workflow run](https://github.com/shirmino/cdebite-data-platform/actions) for current CI/CD status.

## Getting started

**Prerequisites:** Git, Docker Desktop with Compose, AWS CLI, Terraform (1.10+ for native S3 locking), authorized source and Databricks access, and SMTP credentials for alerts.

### 1. Clone the repository

```bash
git clone https://github.com/shirmino/cdebite-data-platform.git
cd cdebite-data-platform
```

### 2. Provision AWS infrastructure

For a new environment only, authenticate with AWS, configure the required Terraform variables locally, and review each plan before applying:

```bash
aws sts get-caller-identity
terraform -chdir=infra/bootstrap init
terraform -chdir=infra/bootstrap plan
terraform -chdir=infra/bootstrap apply
terraform -chdir=infra init
terraform -chdir=infra plan
terraform -chdir=infra apply
```

### 3. Configure source access and secrets

- Configure Supabase credentials and S3 source/raw bucket settings in SSM using the paths referenced in the code.
- Copy the four trackers to private native Google Sheets, enable Google Sheets and Drive APIs, share with a service account, and store its JSON credentials and spreadsheet IDs in SSM.
- Configure the Databricks warehouse, catalog, schemas and volume; grant the OAuth service principal required access and store its connection settings in SSM.

Create a private `.env` in the project root (placeholder values only):

```dotenv
AWS_ACCESS_KEY_ID=<your-access-key>
AWS_SECRET_ACCESS_KEY=<your-secret-key>
AWS_DEFAULT_REGION=eu-central-1
AIRFLOW__SMTP__SMTP_HOST=smtp.gmail.com
AIRFLOW__SMTP__SMTP_STARTTLS=True
AIRFLOW__SMTP__SMTP_SSL=False
AIRFLOW__SMTP__SMTP_PORT=587
AIRFLOW__SMTP__SMTP_USER=<your-email>
AIRFLOW__SMTP__SMTP_PASSWORD=<your-app-password>
AIRFLOW__SMTP__SMTP_MAIL_FROM=<your-email>
```

### 4. Start and run the pipeline

```bash
docker compose up -d --build
docker compose ps
```

Run the initialization service first if required by the Compose configuration. Open [Airflow](http://localhost:8080), unpause `cdebite_end_to_end_pipeline` and trigger a run. Inspect task logs and verify the Gold tables in Databricks.

### 5. Validate and stop

```bash
ruff check source/ dags/
terraform fmt -check -recursive infra
docker compose down
```

Match the Ruff configuration used by CI. To use the published image, run `docker pull uchenmaju/cdebite-data-platform:latest` and configure the required runtime services and secrets.

## Business value

The platform provides a unified foundation for calculating order margins, investigating delivery delays, evaluating promotions and reconciling operational records. Future improvements include persistent incremental watermarks, broader late-arriving data validation and dedicated marketing funnel marts.
