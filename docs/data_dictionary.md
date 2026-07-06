# Data Dictionary
**Project:** Predictive Affinity Engine  
**Last Updated:** Week 1, Day 3

---

## articles.csv — Product Catalog

| Column | Type | Cardinality | Nulls | Description | Feature Use |
|--------|------|-------------|-------|-------------|-------------|
| `article_id` | int64 | 105,542 | 0 | Primary product key | Join key |
| `product_code` | int64 | 47,224 | 0 | Parent product family (multiple colorways share one code) | Content feature |
| `prod_name` | str | 45,875 | 0 | Display name | NLP (TF-IDF) |
| `product_type_no` | int64 | 131 | 0 | Numeric product type | Label-encode |
| `product_type_name` | str | 131 | 0 | Product type (e.g. "Trousers", "Bra") | Label-encode |
| `product_group_name` | str | 19 | 0 | Broader group (e.g. "Garment Upper Body") | One-hot |
| `graphical_appearance_no` | int64 | 30 | 0 | Pattern/texture code | Label-encode |
| `graphical_appearance_name` | str | 30 | 0 | Pattern label (e.g. "Solid", "Stripe") | Label-encode |
| `colour_group_code` | int64 | 50 | 0 | Color group numeric | Label-encode |
| `colour_group_name` | str | 50 | 0 | Color label | Label-encode |
| `perceived_colour_value_id` | int64 | 8 | 0 | Lightness bucket (1–8) | Numeric |
| `perceived_colour_value_name` | str | 8 | 0 | Lightness label ("Dark", "Light") | Label-encode |
| `perceived_colour_master_id` | int64 | 20 | 0 | Master color ID | Numeric |
| `perceived_colour_master_name` | str | 20 | 0 | Master color ("White", "Black") | Label-encode |
| `department_no` | int64 | 299 | 0 | Department numeric code | Label-encode |
| `department_name` | str | 250 | 0 | Department label | Label-encode |
| `index_code` | str | 10 | 0 | Single-char hierarchy index | Label-encode |
| `index_name` | str | 10 | 0 | Index label ("Ladieswear", "Sport") | Label-encode |
| `index_group_no` | int64 | 5 | 0 | Index group numeric | Numeric |
| `index_group_name` | str | 5 | 0 | Index group label | One-hot |
| `section_no` | int64 | 57 | 0 | Section numeric | Label-encode |
| `section_name` | str | 56 | 0 | Section label | Label-encode |
| `garment_group_no` | int64 | 23 | 0 | Garment group numeric | Numeric |
| `garment_group_name` | str | 23 | 0 | Garment group label | Label-encode |
| `detail_desc` | str | 43,405 | 416 | Free-text description | **NLP / fill '' for nulls** |

---

## customers.csv — User Profiles

| Column | Type | Cardinality | Nulls | Null % | Description | Fix | Feature Use |
|--------|------|-------------|-------|--------|-------------|-----|-------------|
| `customer_id` | str | 1,371,980 | 0 | 0% | 64-char hex hash (join key) | — | Embed / lookup |
| `FN` | float64 | 1 (+ NaN) | 895,050 | 65.2% | Fashion news opt-in | NaN → 0 | Binary feature |
| `Active` | float64 | 1 (+ NaN) | 907,576 | 66.1% | Active flag | NaN → 0 | Binary feature |
| `club_member_status` | str | 3 | 6,062 | 0.4% | Loyalty tier | NaN → "UNKNOWN" | Label-encode |
| `fashion_news_frequency` | str | 3 | 16,011 | 1.2% | Newsletter opt-in | NaN → "NONE" | Label-encode |
| `age` | float64 | 84 | 15,861 | 1.2% | Customer age | Impute median (36) + flag | Numeric + binary |
| `postal_code` | str | 352,899 | 0 | 0% | Anonymised postcode | — | High-cardinality; target-encode or drop |

### Encoding Plan — customers

```python
custs['FN'] = custs['FN'].fillna(0).astype('int8')
custs['Active'] = custs['Active'].fillna(0).astype('int8')
custs['age_missing'] = custs['age'].isnull().astype('int8')
custs['age'] = custs['age'].fillna(custs['age'].median())
custs['club_member_status'] = custs['club_member_status'].fillna('UNKNOWN')
custs['fashion_news_frequency'] = custs['fashion_news_frequency'].fillna('NONE')
```

---

## transactions_train.csv — Purchase Log

| Column | Type | Cardinality | Nulls | Description | Feature Use |
|--------|------|-------------|-------|-------------|-------------|
| `t_dat` | datetime | 736 unique dates | 0 | Transaction date | Time features |
| `customer_id` | str | 1,362,281 | 0 | Foreign key → customers | Join key |
| `article_id` | int32 | 104,547 | 0 | Foreign key → articles | Join key |
| `price` | float32 | — | 0 | Normalised price (0–0.59) | Numeric; log-transform |
| `sales_channel_id` | int8 | 2 | 0 | 1=Store, 2=Online | Binary feature |

### Derived Features to Engineer (Week 2)

| Feature | Formula | Rationale |
|---------|---------|-----------|
| `user_purchase_count` | COUNT(txns) per user | Activity level |
| `user_last_purchase_days` | Days since last purchase | Recency |
| `user_avg_price` | MEAN(price) per user | Price sensitivity |
| `item_popularity_7d` | COUNT(txns) in last 7 days | Trending signal |
| `item_popularity_30d` | COUNT(txns) in last 30 days | Seasonal signal |
| `user_category_affinity` | % of buys in product_type | Taste embedding |
| `user_color_preference` | Top 3 color groups | Visual preference |
| `days_since_item_launch` | t_dat - min(t_dat) per item | Item freshness |

---

## Join Strategy

```
transactions ──┬──► customers  (customer_id)
               └──► articles   (article_id)
```

All joins should be **left joins** from `transactions` to avoid dropping rows.  
After joining: ~31M rows × ~37 columns before feature selection.
