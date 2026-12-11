"""Разовая подготовка пустой учебной базы из оригинальных CSV Olist."""
from getpass import getpass
from io import StringIO
from pathlib import Path
import pandas as pd
import psycopg
def load(conn, folder):
    def read(name):
        return pd.read_csv(folder/f"olist_{name}_dataset.csv", dtype=str)
    def save(table, frame):
        buffer=StringIO()
        frame.to_csv(buffer, header=False, index=False)
        # Имена таблиц и колонок ниже заданы в программе.
        with conn.cursor().copy(f"COPY {table} FROM STDIN WITH (FORMAT CSV)") as copy:
            copy.write(buffer.getvalue())
        print(table, len(frame))
    conn.execute("SET search_path TO olist")
    customers=read("customers")
    sellers=read("sellers")
    geo=read("geolocation")
    addresses=[]
    for frame, prefix in [(geo, "geolocation"), (customers, "customer"), (sellers, "seller")]:
        address=frame[[prefix+"_zip_code_prefix", prefix+"_city", prefix+"_state"]].copy()
        address.columns=["zip_prefix", "city", "state"]
        addresses.append(address)
    save("zip_codes(zip_prefix, city, state)", pd.concat(addresses).drop_duplicates("zip_prefix"))
    valid = (
        geo.geolocation_lat.astype(float).between(-90, 90)
        & geo.geolocation_lng.astype(float).between(-180, 180)
    )
    save(
        "geolocation_points(zip_prefix, lat, lng)",
        geo.loc[valid, geo.columns[:3]],
    )
    save(
        "customers(customer_id, customer_unique_id, zip_prefix, customer_city, customer_state)",
        customers[[
            "customer_id",
            "customer_unique_id",
            "customer_zip_code_prefix",
            "customer_city",
            "customer_state",
        ]],
    )
    save("sellers", sellers.iloc[:, :2])
    products=read("products")
    translations=pd.read_csv(
        folder/"product_category_name_translation.csv", dtype=str
    )
    categories=products[["product_category_name"]].dropna().drop_duplicates()
    category_rows=pd.concat([translations, categories]).drop_duplicates(
        "product_category_name"
    )
    save(
        "product_categories(category_name, category_name_en)",
        category_rows[["product_category_name", "product_category_name_english"]],
    )
    save("products", products)
    for table in ["orders", "order_items", "order_payments", "order_reviews"]:
        frame=read(table)
        if table=="order_reviews":
            frame=frame.drop_duplicates(["review_id", "order_id"])
        save(table, frame)
if __name__=="__main__":
    folder=Path(input("Папка с распакованными CSV Olist: ").strip().strip('"'))
    with psycopg.connect(dbname=input("Название пустой учебной базы с таблицами: "),
                         user=input("Пользователь: "), host=input("Сервер [localhost]: ") or "localhost",
                         port=input("Порт [5432]: ") or "5432", password=getpass("Пароль: ")) as conn:
        load(conn, folder)
