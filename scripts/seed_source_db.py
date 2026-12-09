import os
import random
from pathlib import Path
import pandas as pd
from sqlalchemy import create_engine, text


def get_source_engine():
    user = os.getenv("SOURCE_DB_USER", "source_user")
    password = os.getenv("SOURCE_DB_PASSWORD", "source_pass")
    host = os.getenv("SOURCE_DB_HOST_LOCAL") or os.getenv("SOURCE_DB_HOST", "localhost")
    port = os.getenv("SOURCE_DB_PORT_LOCAL") or os.getenv("SOURCE_DB_PORT", "5433")
    db = os.getenv("SOURCE_DB_NAME", "ecommerce_source")
    return create_engine(f"postgresql+psycopg2://{user}:{password}@{host}:{port}/{db}")


def inject_test_anomalies(
    df: pd.DataFrame,
    table_name: str,
    ratio: float = 0.02,
    seed: int = 42,
) -> pd.DataFrame:
    """Injecte ~2 % d'anomalies contrôlées (reproductibles via `seed`)."""
    if df.empty or ratio <= 0:
        return df

    df = df.reset_index(drop=True)  # positions == labels (copie incluse)
    rng = random.Random(f"{table_name}-{seed}")  # graine propre à la table et au chunk

    # Taux variable autour de `ratio` (entre 50 % et 150 % de la valeur cible)
    n_rows = max(1, int(len(df) * rng.uniform(ratio * 0.5, ratio * 1.5)))
    n_rows = min(n_rows, len(df))

    if table_name == "payments" and "payment_value" in df.columns:
        idx = rng.sample(range(len(df)), n_rows)
        df.loc[idx, "payment_value"] = -abs(df.loc[idx, "payment_value"].fillna(10.0))

    if table_name == "orders" and "order_id" in df.columns:
        dups = df.sample(n=n_rows, random_state=rng.randrange(2**32))
        df = pd.concat([df, dups], ignore_index=True)

    return df


def load_csv_to_postgres(csv_path: Path, table_name: str, engine, schema: str = "public", chunksize: int = 5000):
    if not csv_path.exists():
        raise FileNotFoundError(f"Fichier introuvable : {csv_path}")

    base_seed = int(os.getenv("ANOMALY_SEED", "42"))
    print(f"[INFO] Chargement de {csv_path.name} -> {schema}.{table_name}")

    for chunk_number, chunk in enumerate(pd.read_csv(csv_path, chunksize=chunksize)):
        chunk.columns = [col.strip().lower() for col in chunk.columns]
        chunk = inject_test_anomalies(
            chunk,
            table_name=table_name,
            ratio=0.02,
            seed=base_seed + chunk_number,  # graine différente à chaque chunk
        )

        chunk.to_sql(
            name=table_name,
            con=engine,
            schema=schema,
            if_exists="replace" if chunk_number == 0 else "append",
            index=False,
            method="multi",
        )

    with engine.connect() as conn:
        count = conn.execute(text(f"SELECT COUNT(*) FROM {schema}.{table_name}")).scalar()
    print(f"[OK] {schema}.{table_name} : {count} lignes chargées.")


def main():
    data_dir = Path(os.getenv("RAW_CSV_DIR", "data/raw_csv"))
    datasets = {
        "orders": data_dir / "olist_orders_dataset.csv",
        "customers": data_dir / "olist_customers_dataset.csv",
        "payments": data_dir / "olist_order_payments_dataset.csv",
        "products": data_dir / "olist_products_dataset.csv",
    }

    engine = get_source_engine()
    with engine.connect() as conn:
        conn.execute(text("CREATE SCHEMA IF NOT EXISTS source_ecommerce;"))
        conn.commit()

    for table_name, csv_path in datasets.items():
        load_csv_to_postgres(csv_path=csv_path, table_name=table_name, engine=engine, schema="source_ecommerce")


if __name__ == "__main__":
    main()