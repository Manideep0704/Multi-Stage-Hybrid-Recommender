# 🛍️ Predictive Affinity Engine
### Multi-Stage Hybrid Recommender for E-Commerce

> **21-day Data Science + ML Sprint** | Hit Ratio@10 target: > 0.15

---

## 📋 Problem Statement

A mid-sized electronic retail platform suffers from a high **bounce-without-purchase** rate. Users land on product pages but leave because the *Related Items* widget is static or category-based.

This project builds a **multi-stage hybrid recommendation system** that:
- **Stage 1 (Retrieval):** Generates 100–200 candidate items per user using collaborative + popularity signals
- **Stage 2 (Ranking):** Scores candidates with a LightGBM ranker trained on rich features
- **Stage 3 (Serving):** Exposes recommendations via a Streamlit UI with sub-500ms latency

**Input:** Historical transactions, user metadata, product attributes  
**Target:** Interaction probability (implicit feedback → binary label)  
**Type:** Ranking / Classification

---

## 🎯 Success Metrics

| Metric | Baseline | Target |
|--------|----------|--------|
| Hit Ratio @ 10 | ~0.08 | **> 0.15** |
| MRR | ~0.04 | > 0.08 |
| Conversion Rate | 2% | 2.5–3% |
| Inference Latency | N/A | < 500ms |

---

## 📁 Project Structure

```
Multi-Stage Hybrid Recommender/
│
├── dataset/                    # Raw CSVs from Kaggle (H&M dataset)
│   ├── articles.csv            # 105,542 products × 25 attributes
│   ├── customers.csv           # 1,371,980 customers × 7 attributes
│   └── transactions_train.csv  # ~31M transactions (Sep 2018 – Sep 2020)
│
├── data/
│   ├── raw/                    # Symlinks or copies of original CSVs
│   ├── processed/              # Cleaned & merged tables (Parquet)
│   └── features/               # Engineered feature sets (Parquet/NPY)
│
├── notebooks/
│   ├── 01_eda.ipynb            # [Week 1] Data profiling & EDA
│   ├── 02_feature_engineering.ipynb  # [Week 2] Feature construction
│   ├── 03_negative_sampling.ipynb    # [Week 2] Training set creation
│   ├── 04_baseline_model.ipynb       # [Week 2] Popularity baseline
│   └── 05_lgbm_ranker.ipynb          # [Week 3] LightGBM ranking model
│
├── dashboard/
│   └── app.py                  # Streamlit recommendation UI
│
├── sql/
│   └── schema.sql              # DDL for DuckDB / SQLite exploration
│
├── docs/
│   ├── data_dictionary.md      # Column-level documentation
│   ├── feature_spec.md         # Feature engineering decisions
│   └── experiment_log.md       # Model versioning & results
│
└── README.md                   # This file
```

---

## 🗄️ Dataset Schema

### `articles.csv` — Product Catalog (105,542 rows × 25 cols)

| Column | Type | Description |
|--------|------|-------------|
| `article_id` | int64 | Unique product ID (key for joins) |
| `product_code` | int64 | Product family code |
| `prod_name` | str | Product display name |
| `product_type_no` | int64 | Numeric product type code |
| `product_type_name` | str | Product type label (e.g. "Trousers") |
| `product_group_name` | str | Broader product group |
| `graphical_appearance_no` | int64 | Pattern/texture numeric code |
| `graphical_appearance_name` | str | Pattern label (e.g. "Solid", "Stripe") |
| `colour_group_code` | int64 | Color group numeric code |
| `colour_group_name` | str | Color group label |
| `perceived_colour_value_id` | int64 | Lightness bucket ID |
| `perceived_colour_value_name` | str | Lightness label (e.g. "Light") |
| `perceived_colour_master_id` | int64 | Master color ID |
| `perceived_colour_master_name` | str | Master color label (e.g. "White") |
| `department_no` | int64 | Department numeric code |
| `department_name` | str | Department label |
| `index_code` | str | Single-char index code |
| `index_name` | str | Index label (e.g. "Ladieswear") |
| `index_group_no` | int64 | Index group numeric code |
| `index_group_name` | str | Index group label |
| `section_no` | int64 | Section numeric code |
| `section_name` | str | Section label |
| `garment_group_no` | int64 | Garment group numeric code |
| `garment_group_name` | str | Garment group label |
| `detail_desc` | str | Free-text product description (NLP candidate) |

---

### `customers.csv` — User Profiles (1,371,980 rows × 7 cols)

| Column | Type | Description | Notes |
|--------|------|-------------|-------|
| `customer_id` | str | 64-char hex customer hash (join key) | No nulls |
| `FN` | float64 | Fashion news opt-in flag (1.0 or NaN) | ~28% populated |
| `Active` | float64 | Active status flag (1.0 or NaN) | ~28% populated |
| `club_member_status` | str | Loyalty tier | `ACTIVE`, `PRE-CREATE`, `LEFT CLUB` |
| `fashion_news_frequency` | str | Newsletter frequency | `Regularly`, `Monthly`, `None`, NaN |
| `age` | int64 | Customer age | Range 16–99 |
| `postal_code` | str | Anonymised postal code | High cardinality |

---

### `transactions_train.csv` — Purchase Log (~31M rows × 5 cols)

| Column | Type | Description | Notes |
|--------|------|-------------|-------|
| `t_dat` | str→date | Transaction date | Range: 2018-09-20 to 2020-09-22 |
| `customer_id` | str | Foreign key → customers | Same 64-char hex |
| `article_id` | int64 | Foreign key → articles | |
| `price` | float64 | Normalised price (÷ by max) | Small floats, ~0.0008–0.06 |
| `sales_channel_id` | int64 | Channel: 1=Store, 2=Online | |

---

## ⚙️ Setup & Installation

```bash
# 1. Create virtual environment
python -m venv venv
venv\Scripts\activate   # Windows

# 2. Install dependencies
pip install pandas numpy matplotlib seaborn lightgbm scikit-learn streamlit jupyter polars pyarrow tqdm

# 3. Launch EDA notebook
jupyter notebook notebooks/01_eda.ipynb

# 4. Run dashboard (Week 3)
streamlit run dashboard/app.py
```

---

## 🗓️ Sprint Timeline

| Week | Focus | Key Deliverable |
|------|-------|-----------------|
| Week 1 (Days 1–7) | Data Engineering & EDA | EDA notebook: sparsity, seasonality, distributions |
| Week 2 (Days 8–14) | Candidate Gen & Neg Sampling | Training dataset ready for modeling |
| Week 3 (Days 15–21) | Modeling & Deployment | LightGBM ranker + Streamlit UI |

---

## 📖 Data Source

**H&M Personalized Fashion Recommendations** — Kaggle Competition Dataset  
Contains anonymised real transaction data from H&M Group.  
> Note: `transactions_train.csv` is ~3.5GB; always use `dtype` downcasting and chunked reads.

---

## ✅ Best Practices Baked In

1. **Time-based splits only** — no random splits to prevent future leakage
2. **Popularity baseline first** — before any complex model
3. **Experiment logging** — every model version tracked in `docs/experiment_log.md`
4. **dtype downcasting** — `float64→float32`, `int64→int32` for RAM efficiency
5. **Pre-computed recommendations** — for top-N frequent users at serve time
