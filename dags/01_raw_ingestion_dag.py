from datetime import datetime, timedelta, timezone
import os
import pandas as pd
from sqlalchemy import create_engine, text
from airflow import DAG
from airflow.operators.python import PythonOperator

TABLES = ["orders", "customers", "payments", "products"]


def get_engine(prefix: str):
    default_user = "source_user" if prefix == "SOURCE" else "dwh_user"
    default_pass = "source_pass" if prefix == "SOURCE" else "dwh_pass"
    default_host = "postgres_source" if prefix == "SOURCE" else "postgres_dwh"
    default_db = "ecommerce_source" if prefix == "SOURCE" else "ecommerce_dwh"

    user = os.getenv(f"{prefix}_DB_USER", default_user)
    password = os.getenv(f"{prefix}_DB_PASSWORD", default_pass)
    host = os.getenv(f"{prefix}_DB_HOST", default_host)
    port = os.getenv(f"{prefix}_DB_PORT", "5432")
    db = os.getenv(f"{prefix}_DB_NAME", default_db)

    return create_engine(f"postgresql+psycopg2://{user}:{password}@{host}:{port}/{db}")


def ingest_table(table_name: str, chunksize: int = 10000):
    src_engine = get_engine("SOURCE")
    dwh_engine = get_engine("DWH")

    with dwh_engine.begin() as conn:
        conn.execute(text(f"DROP TABLE IF EXISTS raw.{table_name};"))

    first_chunk = True
    query = f"SELECT * FROM source_ecommerce.{table_name}"

    for chunk in pd.read_sql(query, src_engine, chunksize=chunksize):
        chunk["_ingested_at"] = datetime.now(timezone.utc)
        if_exists_mode = "replace" if first_chunk else "append"
        chunk.to_sql(
            name=table_name,
            con=dwh_engine,
            schema="raw",
            if_exists=if_exists_mode,
            index=False,
            method="multi",
        )
        first_chunk = False


default_args = {
    "owner": "data_eng",
    "retries": 2,
    "retry_delay": timedelta(minutes=1),
}

with DAG(
    dag_id="01_raw_ingestion_dag",
    default_args=default_args,
    description="Ingère les tables source_ecommerce vers raw.* dans le Data Warehouse",
    schedule_interval="@daily",
    start_date=datetime(2026, 1, 1, tzinfo=timezone.utc),
    catchup=False,
    tags=["ingestion", "raw", "ecommerce"],
) as dag:
    previous_task = None
    for table in TABLES:
        task = PythonOperator(
            task_id=f"ingest_raw_{table}",
            python_callable=ingest_table,
            op_kwargs={"table_name": table},
        )
        if previous_task:
            previous_task >> task
        previous_task = task