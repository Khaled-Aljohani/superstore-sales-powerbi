# Superstore Sales Dashboard (Power BI)

An interactive Power BI dashboard built on a public retail sales dataset, covering the full workflow: data cleaning in Power Query, a star-schema data model, DAX measures, and a dashboard designed for decision-making.

![Dashboard](dashboard.png)

## Data
- Source: Kaggle (public Superstore Sales dataset)
- 9,800 rows, 18 columns, orders from Jan 2015 to Dec 2018.
- The data has no Profit, Quantity or Discount columns, so the analysis is based on **Sales** only (no profit margin).

## Data Cleaning (Power Query)
| Issue found | Rows | Fix |
|---|---|---|
| Dates stored as text (dd/MM/yyyy) | all | Explicit date parsing with a fixed format |
| Missing Postal Code (all Burlington, Vermont) | 11 | Filled with 05401 (assumption; not used in any measure) |
| Postal Code lost its leading zero | 429 | Kept as text, padded to 5 digits |
| Double spaces in Product Name | 31 | Collapsed to single spaces |
| Exact duplicate record | 1 | Removed (0.012% of sales) |
| Product ID mapped to more than one product name | 32 IDs | Surrogate key on (Product ID + Product Name) |

Checked and found clean: no negative or zero sales, no ship date before order date, consistent customer, region and category mappings.
Large sales values were kept: they are genuine high-priced items, not errors.

Result: 9,799 rows, total sales 2,261,255.41, 4,922 orders, 793 customers.

## Data Model
Star schema: `FactSales` (grain: one product line within an order) with `DimDate`, `DimCustomer`, `DimProduct` and `DimGeography`. All relationships are one-to-many with single-direction filtering. A check step in Power Query fails the refresh if the fact row count changes or a dimension key is missing.

## DAX Measures
Total Sales, Order Count, Avg Order Value, Sales PY, Sales YoY %, and more. See [`02_DAX_Measures.dax`](02_DAX_Measures.dax).

## Key Findings
- 2018 sales reached about 722K, up 20.3% on 2017, after a 4.2% dip in 2016.
- The West region leads with roughly 34% of 2018 sales; California is the top state.
- Sales rise toward the end of each year.

## Files
- `01_PowerQuery_M.pq`: Power Query (M) queries
- `02_DAX_Measures.dax`: DAX measures
- `dashboard.png`: dashboard screenshot

## Notes
Learning project built with AI assistance; I reviewed the logic and verified the numbers against independent calculations.
