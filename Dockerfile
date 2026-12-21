FROM apache/airflow:2.10.4-python3.12

USER root
RUN apt-get update && apt-get install -y --no-install-recommends \
    git \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

USER airflow

COPY requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir -r /tmp/requirements.txt

COPY --chown=airflow:root dags/ /opt/airflow/dags/
COPY --chown=airflow:root source/ /opt/airflow/cdebite-data-platform/source/
COPY --chown=airflow:root dbt_cdebite/ /opt/airflow/cdebite-data-platform/dbt_cdebite/
COPY --chown=airflow:root infra/ /opt/airflow/cdebite-data-platform/infra/

ENV PYTHONPATH="/opt/airflow/cdebite-data-platform"