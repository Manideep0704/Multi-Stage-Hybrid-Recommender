"""
run_queries.py — Execute DuckDB SQL practice queries interactively
Project: Predictive Affinity Engine

Usage:
    python sql/run_queries.py              # runs all sections
    python sql/run_queries.py --section 2  # runs only Section 2 (Item Popularity)

Requirements:
    pip install duckdb pandas tabulate
"""

import sys
import argparse
import duckdb
import pandas as pd

pd.set_option('display.max_columns', 20)
pd.set_option('display.width', 120)
pd.set_option('display.float_format', '{:,.4f}'.format)

# ------------------------------------------------------------------------------
con = duckdb.connect()

print("[*] Registering DuckDB views over CSVs (no copy)...")
con.execute("""
    CREATE OR REPLACE VIEW articles AS
        SELECT * FROM read_csv_auto('dataset/articles.csv');

    CREATE OR REPLACE VIEW customers AS
        SELECT * FROM read_csv_auto('dataset/customers.csv');

    CREATE OR REPLACE VIEW transactions AS
        SELECT
            CAST(t_dat        AS DATE)    AS t_dat,
            customer_id,
            CAST(article_id   AS INTEGER) AS article_id,
            CAST(price        AS FLOAT)   AS price,
            CAST(sales_channel_id AS TINYINT) AS sales_channel_id
        FROM read_csv_auto('dataset/transactions_train.csv');
""")
print("[OK] Views ready\n")

# ------------------------------------------------------------------------------
QUERIES = {
    "1.1 Row counts per table": """
        SELECT 'articles'     AS tbl, COUNT(*) AS n FROM articles
        UNION ALL
        SELECT 'customers',          COUNT(*)        FROM customers
        UNION ALL
        SELECT 'transactions',       COUNT(*)        FROM transactions
    """,

    "1.2 Transaction date range": """
        SELECT
            MIN(t_dat) AS earliest_date,
            MAX(t_dat) AS latest_date,
            DATEDIFF('day', MIN(t_dat), MAX(t_dat)) AS span_days
        FROM transactions
    """,

    "1.3 Active vs registered customers": """
        SELECT
            (SELECT COUNT(DISTINCT customer_id) FROM customers)    AS registered,
            (SELECT COUNT(DISTINCT customer_id) FROM transactions) AS transacted,
            ROUND(
                (SELECT COUNT(DISTINCT customer_id) FROM transactions)::FLOAT /
                (SELECT COUNT(*) FROM customers) * 100, 2
            ) AS pct_active
    """,

    "1.4 Null audit — customers": """
        SELECT
            COUNT(*) - COUNT(FN)                     AS fn_nulls,
            COUNT(*) - COUNT(Active)                 AS active_nulls,
            COUNT(*) - COUNT(club_member_status)     AS club_status_nulls,
            COUNT(*) - COUNT(fashion_news_frequency) AS news_freq_nulls,
            COUNT(*) - COUNT(age)                    AS age_nulls
        FROM customers
    """,

    "2.1 Top 10 globally purchased articles": """
        SELECT
            t.article_id,
            a.prod_name,
            a.product_group_name,
            COUNT(*) AS purchase_count
        FROM transactions t
        JOIN articles a USING (article_id)
        GROUP BY t.article_id, a.prod_name, a.product_group_name
        ORDER BY purchase_count DESC
        LIMIT 10
    """,

    "2.3 Sales by department (top 10)": """
        SELECT
            a.department_name,
            COUNT(*) AS total_purchases,
            COUNT(DISTINCT t.customer_id) AS unique_buyers,
            ROUND(AVG(t.price), 4) AS avg_price,
            ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct_of_total
        FROM transactions t
        JOIN articles a USING (article_id)
        GROUP BY a.department_name
        ORDER BY total_purchases DESC
        LIMIT 10
    """,

    "2.4 Power-law / Pareto check": """
        WITH item_counts AS (
            SELECT article_id, COUNT(*) AS cnt
            FROM transactions GROUP BY article_id
        ),
        ranked AS (
            SELECT
                cnt,
                SUM(cnt) OVER (ORDER BY cnt DESC) AS cumulative_cnt,
                SUM(cnt) OVER ()                  AS total_cnt,
                ROW_NUMBER() OVER (ORDER BY cnt DESC) AS rn,
                COUNT(*) OVER ()                  AS total_items
            FROM item_counts
        )
        SELECT
            rn AS item_rank,
            ROUND(rn * 100.0 / total_items, 2) AS pct_items,
            ROUND(cumulative_cnt * 100.0 / total_cnt, 2) AS cumulative_pct_sales
        FROM ranked
        WHERE rn IN (100, 500, 1000, 2000, 5000, 10000, 20000, 50000)
        ORDER BY rn
    """,

    "3.1 Transactions per user — percentiles": """
        SELECT
            percentile_cont(0.25) WITHIN GROUP (ORDER BY txn_count) AS p25,
            percentile_cont(0.50) WITHIN GROUP (ORDER BY txn_count) AS p50_median,
            percentile_cont(0.75) WITHIN GROUP (ORDER BY txn_count) AS p75,
            percentile_cont(0.90) WITHIN GROUP (ORDER BY txn_count) AS p90,
            percentile_cont(0.99) WITHIN GROUP (ORDER BY txn_count) AS p99,
            ROUND(AVG(txn_count), 2) AS mean,
            MAX(txn_count) AS max_txns
        FROM (
            SELECT customer_id, COUNT(*) AS txn_count
            FROM transactions GROUP BY customer_id
        ) sub
    """,

    "3.2 Cold-start users (purchased only once)": """
        SELECT
            COUNT(*) AS one_time_buyers,
            ROUND(COUNT(*) * 100.0 / (
                SELECT COUNT(DISTINCT customer_id) FROM transactions
            ), 2) AS pct_of_active_users
        FROM (
            SELECT customer_id FROM transactions
            GROUP BY customer_id HAVING COUNT(*) = 1
        ) sub
    """,

    "3.3 RFM-light user segmentation": """
        WITH user_stats AS (
            SELECT
                customer_id,
                COUNT(*) AS frequency,
                DATEDIFF('day', MAX(t_dat),
                    (SELECT MAX(t_dat) FROM transactions)) AS recency_days,
                AVG(price) AS avg_price
            FROM transactions GROUP BY customer_id
        )
        SELECT
            CASE
                WHEN frequency = 1               THEN '1. One-time buyer'
                WHEN frequency BETWEEN 2 AND 5   THEN '2. Occasional (2-5)'
                WHEN frequency BETWEEN 6 AND 20  THEN '3. Regular (6-20)'
                WHEN frequency > 20              THEN '4. Power user (20+)'
            END AS segment,
            COUNT(*) AS n_users,
            ROUND(AVG(frequency), 1) AS avg_purchases,
            ROUND(AVG(recency_days), 0) AS avg_recency_days,
            ROUND(AVG(avg_price), 4) AS avg_spend
        FROM user_stats
        GROUP BY 1 ORDER BY 1
    """,

    "4.1 Time-based train/test split": """
        WITH split AS (
            SELECT
                t_dat, customer_id, article_id,
                CASE WHEN t_dat < DATE '2020-09-08' THEN 'TRAIN' ELSE 'TEST' END AS split
            FROM transactions
        )
        SELECT
            split,
            COUNT(*) AS n_rows,
            COUNT(DISTINCT customer_id) AS n_customers,
            COUNT(DISTINCT article_id)  AS n_articles,
            MIN(t_dat) AS date_start,
            MAX(t_dat) AS date_end
        FROM split
        GROUP BY split ORDER BY split
    """,

    "4.2 Leakage check — evaluable users in both splits": """
        WITH train_users AS (
            SELECT DISTINCT customer_id FROM transactions WHERE t_dat <  DATE '2020-09-08'
        ),
        test_users AS (
            SELECT DISTINCT customer_id FROM transactions WHERE t_dat >= DATE '2020-09-08'
        ),
        both_users AS (
            SELECT customer_id FROM train_users
            INTERSECT
            SELECT customer_id FROM test_users
        )
        SELECT
            (SELECT COUNT(*) FROM both_users)  AS in_both,
            (SELECT COUNT(*) FROM test_users)  AS test_users_total,
            ROUND(
                (SELECT COUNT(*) FROM both_users) * 100.0 /
                (SELECT COUNT(*) FROM test_users), 2
            )                                  AS pct_evaluable
    """,

    "4.3 New (cold-start) items in test set": """
        SELECT COUNT(DISTINCT article_id) AS new_items_in_test
        FROM transactions
        WHERE t_dat >= DATE '2020-09-08'
          AND article_id NOT IN (
              SELECT DISTINCT article_id FROM transactions
              WHERE t_dat < DATE '2020-09-08'
          )
    """,
}


def run_all(section_filter=None):
    """Run all queries, optionally filtered by section number prefix."""
    for name, sql in QUERIES.items():
        if section_filter and not name.startswith(section_filter):
            continue

        print(f"\n{'-'*70}")
        print(f"  [Q] {name}")
        print(f"{'-'*70}")
        try:
            result = con.execute(sql.strip()).df()
            print(result.to_string(index=False))
        except Exception as e:
            print(f"  [Error] {e}")

    print(f"\n{'='*70}")
    print("  [DONE] All queries complete")
    print(f"{'='*70}\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Run DuckDB SQL practice queries")
    parser.add_argument("--section", type=str, default=None,
                        help="Filter by section prefix, e.g. '2' for Section 2 queries")
    args = parser.parse_args()

    run_all(section_filter=args.section)
