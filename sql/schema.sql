-- =============================================================================
-- schema.sql — DuckDB Schema & SQL Practice Queries
-- Project : Predictive Affinity Engine: Multi-Stage Hybrid Recommender
-- Week    : 1 · Day 4
-- Engine  : DuckDB (run locally — no server needed)
--
-- HOW TO RUN:
--   pip install duckdb
--   python sql/run_queries.py              (runs all queries interactively)
--   python sql/run_queries.py --section 2  (runs only Section 2 queries)
--
-- NOTE: Do NOT run this file with duckdb.sql() directly — it executes only
--       one statement. Use run_queries.py which handles multi-statement files.
-- =============================================================================


-- =============================================================================
-- SECTION 0: SETUP — load CSVs as DuckDB views (no copy needed)
-- =============================================================================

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


-- =============================================================================
-- SECTION 1: BASIC PROFILING
-- Answers the interview question: "Walk me through the dataset"
-- =============================================================================

-- Q1.1: How many rows in each table?
SELECT 'articles'     AS tbl, COUNT(*) AS n FROM articles
UNION ALL
SELECT 'customers',          COUNT(*)        FROM customers
UNION ALL
SELECT 'transactions',       COUNT(*)        FROM transactions;

-- Q1.2: What is the date range of transactions?
SELECT
    MIN(t_dat) AS earliest_date,
    MAX(t_dat) AS latest_date,
    DATEDIFF('day', MIN(t_dat), MAX(t_dat)) AS span_days
FROM transactions;

-- Q1.3: How many unique customers actually transacted vs registered?
SELECT
    (SELECT COUNT(DISTINCT customer_id) FROM customers)    AS registered_customers,
    (SELECT COUNT(DISTINCT customer_id) FROM transactions) AS active_customers,
    ROUND(
        (SELECT COUNT(DISTINCT customer_id) FROM transactions)::FLOAT /
        (SELECT COUNT(*) FROM customers) * 100, 2
    ) AS pct_active;

-- Q1.4: Null audit — customers table
SELECT
    COUNT(*) - COUNT(FN)                     AS fn_nulls,
    COUNT(*) - COUNT(Active)                 AS active_nulls,
    COUNT(*) - COUNT(club_member_status)     AS club_status_nulls,
    COUNT(*) - COUNT(fashion_news_frequency) AS news_freq_nulls,
    COUNT(*) - COUNT(age)                    AS age_nulls
FROM customers;


-- =============================================================================
-- SECTION 2: ITEM POPULARITY
-- Core of the Stage-1 candidate generator
-- =============================================================================

-- Q2.1: Top 20 globally most purchased articles (the popularity baseline)
SELECT
    t.article_id,
    a.prod_name,
    a.product_group_name,
    COUNT(*)                                          AS purchase_count,
    RANK() OVER (ORDER BY COUNT(*) DESC)              AS popularity_rank
FROM transactions t
JOIN articles a USING (article_id)
GROUP BY t.article_id, a.prod_name, a.product_group_name
ORDER BY purchase_count DESC
LIMIT 20;

-- Q2.2: Rolling 7-day popularity (last 7 days of training data)
-- This is what we use as a recency-weighted candidate list
SELECT
    article_id,
    COUNT(*) AS purchases_last_7d
FROM transactions
WHERE t_dat >= (SELECT MAX(t_dat) FROM transactions) - INTERVAL '7 days'
  AND t_dat <  (SELECT MAX(t_dat) FROM transactions) - INTERVAL '14 days'  -- train only
GROUP BY article_id
ORDER BY purchases_last_7d DESC
LIMIT 50;

-- Q2.3: Popularity by department — which departments drive most volume?
SELECT
    a.department_name,
    COUNT(*)                                    AS total_purchases,
    COUNT(DISTINCT t.customer_id)               AS unique_buyers,
    ROUND(AVG(t.price), 4)                      AS avg_price,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) AS pct_of_total
FROM transactions t
JOIN articles a USING (article_id)
GROUP BY a.department_name
ORDER BY total_purchases DESC
LIMIT 15;

-- Q2.4: Power-law check — Pareto distribution of items
-- "What % of items account for 80% of transactions?"
WITH item_counts AS (
    SELECT
        article_id,
        COUNT(*) AS cnt
    FROM transactions
    GROUP BY article_id
),
ranked AS (
    SELECT
        article_id,
        cnt,
        SUM(cnt) OVER (ORDER BY cnt DESC) AS cumulative_cnt,
        SUM(cnt) OVER ()                  AS total_cnt,
        ROW_NUMBER() OVER (ORDER BY cnt DESC) AS rn,
        COUNT(*) OVER ()                  AS total_items
    FROM item_counts
)
SELECT
    rn                                                 AS item_rank,
    cnt                                                AS purchase_count,
    ROUND(rn * 100.0 / total_items, 2)                AS pct_items,
    ROUND(cumulative_cnt * 100.0 / total_cnt, 2)      AS cumulative_pct_sales
FROM ranked
WHERE rn IN (100, 500, 1000, 2000, 5000, 10000, 20000, 50000)
ORDER BY rn;


-- =============================================================================
-- SECTION 3: USER BEHAVIOUR
-- Answers interview questions about cold-start and user segmentation
-- =============================================================================

-- Q3.1: Transaction count distribution per user
SELECT
    percentile_cont(0.25) WITHIN GROUP (ORDER BY txn_count) AS p25,
    percentile_cont(0.50) WITHIN GROUP (ORDER BY txn_count) AS median,
    percentile_cont(0.75) WITHIN GROUP (ORDER BY txn_count) AS p75,
    percentile_cont(0.90) WITHIN GROUP (ORDER BY txn_count) AS p90,
    percentile_cont(0.99) WITHIN GROUP (ORDER BY txn_count) AS p99,
    AVG(txn_count)                                           AS mean,
    MAX(txn_count)                                           AS max_txns
FROM (
    SELECT customer_id, COUNT(*) AS txn_count
    FROM transactions
    GROUP BY customer_id
) sub;

-- Q3.2: Cold-start users — purchased only once (no collaborative signal)
SELECT
    COUNT(*) AS one_time_buyers,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(DISTINCT customer_id) FROM transactions), 2)
        AS pct_of_active_users
FROM (
    SELECT customer_id
    FROM transactions
    GROUP BY customer_id
    HAVING COUNT(*) = 1
) sub;

-- Q3.3: Repeat buyers segmentation (RFM-light)
WITH user_stats AS (
    SELECT
        customer_id,
        COUNT(*)                                                   AS frequency,
        DATEDIFF('day', MIN(t_dat), MAX(t_dat))                    AS tenure_days,
        DATEDIFF('day', MAX(t_dat),
            (SELECT MAX(t_dat) FROM transactions))                  AS recency_days,
        AVG(price)                                                 AS avg_price
    FROM transactions
    GROUP BY customer_id
)
SELECT
    CASE
        WHEN frequency = 1                       THEN '1. One-time buyer'
        WHEN frequency BETWEEN 2 AND 5           THEN '2. Occasional (2–5)'
        WHEN frequency BETWEEN 6 AND 20          THEN '3. Regular (6–20)'
        WHEN frequency > 20                      THEN '4. Power user (20+)'
    END AS segment,
    COUNT(*)                   AS n_users,
    ROUND(AVG(frequency), 1)   AS avg_purchases,
    ROUND(AVG(recency_days), 0) AS avg_recency_days,
    ROUND(AVG(avg_price), 4)   AS avg_spend
FROM user_stats
GROUP BY 1
ORDER BY 1;

-- Q3.4: User-category affinity — which product groups does each user prefer?
-- (Sample: top 5 categories per user for a sample of 10 users)
WITH user_cat AS (
    SELECT
        t.customer_id,
        a.product_group_name,
        COUNT(*) AS cnt,
        RANK() OVER (PARTITION BY t.customer_id ORDER BY COUNT(*) DESC) AS rnk
    FROM transactions t
    JOIN articles a USING (article_id)
    GROUP BY t.customer_id, a.product_group_name
)
SELECT customer_id, product_group_name, cnt, rnk
FROM user_cat
WHERE rnk <= 3
  AND customer_id IN (
      SELECT DISTINCT customer_id FROM transactions LIMIT 10
  )
ORDER BY customer_id, rnk;


-- =============================================================================
-- SECTION 4: TIME-SERIES SPLIT VALIDATION
-- The most critical query — ensures no future leakage
-- =============================================================================

-- Q4.1: Define the split and confirm sizes
WITH split AS (
    SELECT
        t_dat,
        customer_id,
        article_id,
        CASE WHEN t_dat < DATE '2020-09-08' THEN 'TRAIN' ELSE 'TEST' END AS split
    FROM transactions
)
SELECT
    split,
    COUNT(*)                          AS n_rows,
    COUNT(DISTINCT customer_id)       AS n_customers,
    COUNT(DISTINCT article_id)        AS n_articles,
    MIN(t_dat)                        AS date_start,
    MAX(t_dat)                        AS date_end
FROM split
GROUP BY split
ORDER BY split;

-- Q4.2: Leakage check — users in BOTH train and test (expected: most users)
-- These are users we CAN evaluate. Users only in test = cold-start at eval time.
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
    (SELECT COUNT(*) FROM both_users)      AS in_both,
    (SELECT COUNT(*) FROM test_users)      AS test_users_total,
    ROUND(
        (SELECT COUNT(*) FROM both_users) * 100.0 /
        (SELECT COUNT(*) FROM test_users), 2
    )                                      AS pct_evaluable;

-- Q4.3: New items in test not seen in train (cold-start items)
SELECT
    COUNT(DISTINCT article_id) AS new_items_in_test
FROM transactions
WHERE t_dat >= DATE '2020-09-08'
  AND article_id NOT IN (
      SELECT DISTINCT article_id FROM transactions
      WHERE t_dat < DATE '2020-09-08'
  );


-- =============================================================================
-- SECTION 5: FEATURE PREVIEW
-- Raw SQL equivalents of the features we'll engineer in Python (Week 2)
-- Useful to validate Python feature values against ground truth
-- =============================================================================

-- Q5.1: User-level features (the building blocks of our feature store)
CREATE OR REPLACE VIEW v_user_features AS
SELECT
    customer_id,
    COUNT(*)                                              AS user_purchase_count,
    COUNT(DISTINCT article_id)                            AS user_unique_items,
    COUNT(DISTINCT DATE_TRUNC('month', t_dat))            AS user_active_months,
    ROUND(AVG(price), 6)                                  AS user_avg_price,
    ROUND(STDDEV(price), 6)                               AS user_price_stddev,
    MIN(price)                                            AS user_min_price,
    MAX(price)                                            AS user_max_price,
    DATEDIFF('day', MIN(t_dat), MAX(t_dat))               AS user_tenure_days,
    DATEDIFF('day', MAX(t_dat),
        (SELECT MAX(t_dat) FROM transactions))            AS user_recency_days,
    COUNT(CASE WHEN sales_channel_id = 2 THEN 1 END) * 1.0 /
        COUNT(*)                                          AS user_online_ratio
FROM transactions
GROUP BY customer_id;

-- Q5.2: Item-level features
CREATE OR REPLACE VIEW v_item_features AS
SELECT
    article_id,
    COUNT(*)                                              AS item_global_popularity,
    COUNT(DISTINCT customer_id)                           AS item_unique_buyers,
    ROUND(AVG(price), 6)                                  AS item_avg_price,
    MIN(t_dat)                                            AS item_first_seen,
    MAX(t_dat)                                            AS item_last_seen,
    DATEDIFF('day', MIN(t_dat),
        (SELECT MAX(t_dat) FROM transactions))            AS item_days_on_market,
    COUNT(CASE WHEN t_dat >= DATE '2020-08-01' THEN 1 END)
                                                          AS item_pop_last_30d,
    COUNT(CASE WHEN t_dat >= DATE '2020-08-25' THEN 1 END)
                                                          AS item_pop_last_7d
FROM transactions
GROUP BY article_id;

-- Q5.3: Spot-check a few user feature values
SELECT *
FROM v_user_features
LIMIT 5;

-- Q5.4: Top items by recent (30d) popularity — Stage 1 candidate pool
SELECT
    f.article_id,
    a.prod_name,
    a.product_group_name,
    f.item_pop_last_30d,
    f.item_pop_last_7d,
    f.item_global_popularity
FROM v_item_features f
JOIN articles a USING (article_id)
ORDER BY f.item_pop_last_30d DESC
LIMIT 20;


-- =============================================================================
-- SECTION 6: NEGATIVE SAMPLING PREVIEW
-- How we'll build our training set in Week 2
-- =============================================================================

-- Q6.1: For a single user, show their positive items and sample negatives
-- This illustrates the negative sampling concept before we do it at scale in Python
WITH user_purchases AS (
    SELECT DISTINCT article_id
    FROM transactions
    WHERE customer_id = (
        SELECT customer_id FROM transactions GROUP BY customer_id
        ORDER BY COUNT(*) DESC LIMIT 1 OFFSET 0
    )
),
sample_negatives AS (
    SELECT article_id
    FROM articles
    WHERE article_id NOT IN (SELECT article_id FROM user_purchases)
    USING SAMPLE 10 ROWS
)
SELECT 'POSITIVE' AS label, article_id FROM user_purchases   LIMIT 10
UNION ALL
SELECT 'NEGATIVE' AS label, article_id FROM sample_negatives;


-- =============================================================================
-- END OF FILE
-- =============================================================================
-- Next steps for the SQL learner:
--   1. Run Q2.4 (Pareto check) and record the item-coverage numbers
--   2. Run Q3.3 (RFM segmentation) to understand user distribution
--   3. Validate v_user_features against the Python feature engineering output
--   4. Use Q4.1 to confirm the train/test split before modeling
-- =============================================================================
