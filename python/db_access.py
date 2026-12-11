import csv
from datetime import datetime
from getpass import getpass
from pathlib import Path
from uuid import UUID
import pandas as pd
import psycopg
PROJECT_DIR=Path(__file__).resolve().parent
def read_csv(filename):
    with (PROJECT_DIR / filename).open(encoding="utf-8-sig", newline="") as file:
        return list(csv.DictReader(file))
def load_products(conn):
    categories=[
        (row["category_name"], row["category_name_en"] or None)
        for row in read_csv("categories.csv")
    ]
    products=[
        (row["product_id"], row["category_name"] or None, row["weight_g"] or None)
        for row in read_csv("products.csv")
    ]
    with conn.transaction(), conn.cursor() as cur:
        cur.executemany("""
            INSERT INTO olist.product_categories (category_name, category_name_en)
            VALUES (%s, %s)
            ON CONFLICT (category_name) DO NOTHING
        """, categories)
        cur.executemany("""
            INSERT INTO olist.products (product_id, category_name, weight_g)
            VALUES (%s, %s, %s)
            ON CONFLICT (product_id) DO NOTHING
        """, products)
def print_quality(conn):
    total, missing_names, duplicates=conn.execute("""
        SELECT COUNT(*),
               COUNT(*)-COUNT(category_name_en),
               COUNT(category_name)-COUNT(DISTINCT category_name)
        FROM olist.product_categories
    """).fetchone()
    print(f"Категории: {total} | без перевода: {missing_names} | повторов: {duplicates}")
    total, missing_categories, missing_weights, duplicates=conn.execute("""
        SELECT COUNT(*),
               COUNT(*)-COUNT(category_name),
               COUNT(*)-COUNT(weight_g),
               COUNT(product_id)-COUNT(DISTINCT product_id)
        FROM olist.products
    """).fetchone()
    print(
        f"Товары: {total} | без категории: {missing_categories} | "
        f"без веса: {missing_weights} | повторов: {duplicates}"
    )
def main():
    database=input("База PostgreSQL [olist_practice]: ").strip() or "olist_practice"
    user=input("Пользователь PostgreSQL [postgres]: ").strip() or "postgres"
    password=getpass("Пароль PostgreSQL: ")
    with psycopg.connect(
        host="127.0.0.1",
        port=5432,
        dbname=database,
        user=user,
        password=password,
        autocommit=True,
    ) as conn:
        load_products(conn)
        print_quality(conn)
        with conn.cursor() as cur:
            cur.execute("""
                SELECT seller_id, city, state, orders_cnt, revenue, avg_score, risk_level
                FROM olist.mv_seller_showcase
                ORDER BY seller_id
            """)
            columns=[column.name for column in cur.description]
            rows=cur.fetchall()
            if not rows:
                print("Витрина пуста")
                return
            first_seller=rows[0][0]
            entered_id=input(f"ID продавца [Enter — {first_seller}]: ").strip()
            seller_id=UUID(entered_id) if entered_id else first_seller
            cur.execute("""
                SELECT seller_id, city, state, orders_cnt, revenue, avg_score, risk_level
                FROM olist.mv_seller_showcase
                WHERE seller_id=%s
            """, (seller_id,))
            print("Продавец:", cur.fetchone() or "Запись не найдена")
    timestamp=datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    output=PROJECT_DIR/f"sellers_{timestamp}.csv"
    pd.DataFrame(rows, columns=columns).to_csv(
        output, index=False, encoding="utf-8-sig"
    )
    print(f"Выгружено продавцов: {len(rows):,}")
    print(f"Файл: {output}")
if __name__=="__main__":
    main()