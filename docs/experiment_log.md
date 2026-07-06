# Experiment Log
**Project:** Predictive Affinity Engine — Multi-Stage Hybrid Recommender

> Track every model iteration here. No experiment should go undocumented.

---

## Log Format

```
### [EXP-###] Experiment Title
- **Date:** YYYY-MM-DD
- **Week/Day:** Week X, Day Y
- **Author:** [name]
- **Feature Set:** v[N] — description
- **Model:** [model type + key hyperparams]
- **Split:** time-based cutoff [date]
- **Hit Ratio@10:** X.XXX
- **MRR:** X.XXX
- **Notes:** What worked / what didn't
```

---

## Baseline Experiments

### [EXP-001] Popularity Baseline (Global)
- **Date:** Week 2
- **Description:** Recommend the top-10 globally most purchased items (by count in train set) to every user
- **Feature Set:** None — pure count-based
- **Model:** Rank by `transaction_count DESC`, same list for all users
- **Expected Hit Ratio@10:** ~0.07–0.09
- **Notes:** This is the floor — LightGBM ranker must beat this

### [EXP-002] Recency-Weighted Popularity (Last 7 days)
- **Date:** Week 2
- **Description:** Same as EXP-001 but restricted to last 7 days of training data
- **Feature Set:** None — count-based with time filter
- **Expected Hit Ratio@10:** ~0.09–0.11 (better for seasonal items)
- **Notes:** Surprisingly competitive; used as candidate generation in Stage 1

---

## Planned Experiments

| ID | Model | Feature Set | Status |
|----|-------|-------------|--------|
| EXP-003 | LightGBM Classifier (binary) | v1: basic user + item stats | 🔲 Planned |
| EXP-004 | LightGBM Ranker (LambdaRank) | v1: basic | 🔲 Planned |
| EXP-005 | LightGBM Ranker | v2: + rolling popularity features | 🔲 Planned |
| EXP-006 | LightGBM Ranker | v3: + user-category affinity | 🔲 Planned |
| EXP-007 | LightGBM Ranker | v4: + price sensitivity features | 🔲 Planned |
| EXP-008 | Final model with tuned hyperparams | v4 | 🔲 Planned |

---

## Feature Set Versions

| Version | Features Added | Notes |
|---------|----------------|-------|
| v1 | `user_purchase_count`, `item_popularity_global`, `article_id` label-encoded meta | Baseline feature set |
| v2 | + `item_popularity_7d`, `item_popularity_30d`, `days_since_item_launch` | Rolling popularity |
| v3 | + `user_avg_price`, `user_top_product_type`, `user_category_affinity` | User taste |
| v4 | + `user_last_purchase_days`, `user_color_preference`, `price_ratio` | Recency + price |

---

## Results Tracker

| EXP ID | Model | Feature Set | HR@10 | MRR | Notes |
|--------|-------|-------------|-------|-----|-------|
| EXP-001 | Popularity | — | TBD | TBD | Global top-10 |
| EXP-002 | Popularity (7d) | — | TBD | TBD | Weekly trending |
| Target | LightGBM Ranker | v4 | **> 0.15** | > 0.08 | Project goal |
