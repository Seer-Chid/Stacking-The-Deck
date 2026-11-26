# Stacking the Deck: SEC Form 4 Analytics in the Gaming and Casino Sector

ISA 4060 Big Data Analytics, Utah Tech University. Faculty mentor: Dr. David Olsen
Team: Justin Becerra, Maxwell Jones, Gabe Monaghan, Seer Child (Fall 2026)

## What this project does

Company insiders (officers, directors and 10% owners) must report their trades in their own company's stock to the SEC on Form 4. Using about 3.9 million Form 4 filings from 2006 to 2022, we tested:

- **H1:** Do casino operators' insiders make more voluntary trades than insiders at similar-sized hotel, recreation, restaurant and cruise companies? **Not supported.** After controlling for size and year, casinos make about 33% fewer voluntary trades (p = 0.009).
- **H2:** Do casino operators headquartered in Las Vegas trade more than other casino operators? **Supported in the unadjusted analysis only.** More trades per year (9 vs. 6, p = 0.012), but the relationship is no longer statistically significant after controlling for company size and year, which suggests size may account for much of the difference.

"Voluntary" (discretionary) trades are open-market purchases (code P) and sales (code S), not counting sales under 10b5-1 trading plans. Routine transactions (option exercises, tax withholding, grants, gifts) are left out.

## How raw data became results

```
casinofire SQL Server database (3.9M Form 4 filings)
  └─ SQL Q1-Q4 ......... profile, classify trades, roll up to company-years
       └─ python/01 ..... tag casino and gaming companies       -> company_year_dataset_2006_2022.csv
       └─ python/02 ..... current SIC codes from the SEC         -> sec_company_info.csv
       └─ python/03 ..... casino + peer company list             -> company_years.csv (297 companies, 2,546 rows)
            └─ notebooks/04, 05 (Dr. Olsen) .. total assets and year-specific SIC
  └─ SQL import ........ three tables back into SQL Server
  └─ SQL Q5-Q10 ........ data checks, final view vw_FINAL_DATASET (2,099 rows)
  └─ SQL Q16 ........... export                                -> final_dataset.csv
       └─ notebooks/06 .. ten methods, H1 and H2 results, charts
  └─ SQL Q14, Q17 ...... quarterly casino activity             -> quarterly_view_casino_insider.csv
       └─ notebooks/07 .. quarterly view
```

## Files

| Path | What it is |
| --- | --- |
| `sql/stacking_the_deck_queries.sql` | Every SQL query (Q1 to Q17), numbered and commented with its purpose and result. RUN ORDER at the bottom. |
| `python/casino_companies.py` | Hand-checked casino and gaming company list by CIK, with headquarters |
| `python/01_prepare_company_years.py` | Cleans the Q4 export and tags casino and gaming companies |
| `python/02_pull_current_sic.py` | Pulls current SIC codes from SEC bulk files and the EDGAR API |
| `python/03_build_company_list.py` | Builds the casino and peer company-year list for Dr. Olsen's notebooks |
| `notebooks/04_olsen_company_size.ipynb` | Dr. Olsen's notebook: total assets and revenue from SEC XBRL (2009 on) |
| `notebooks/05_olsen_historical_sic.ipynb` | Dr. Olsen's notebook: the SIC code each company filed under in each year |
| `notebooks/06_main_analysis.ipynb` | All ten methods with outputs, a context cell before and a findings cell after every step |
| `notebooks/07_quarterly_casino_activity.ipynb` | Quarterly casino purchases and sales (Q14 output) |
| `docs/SEC_Form4_CasinoFire_Data_Dictionary.xlsx` | Data dictionary: original tables, our three added tables and the final view |
| `docs/casino_companies.xlsx` | The casino company list with notes on exclusions |
| `docs/Stacking_the_Deck_Final_Report.docx` | The final report |
| `data/README.md` | Which data files go in `data/` and which step creates each |

## How to reproduce

1. **SQL Server (SSMS).** Open `sql/stacking_the_deck_queries.sql`. Run Q1 to Q4 against the casinofire database. Save the Q4 result as `data/q4_company_year_export.csv`.
2. **Python scripts** (Python 3.10+, `pip install pandas requests`), from the repo folder:
   ```
   python python/01_prepare_company_years.py
   python python/02_pull_current_sic.py      # set SEC_EMAIL first; takes a while
   python python/03_build_company_list.py
   ```
   Step 3 should report 297 companies and 2,546 company-years.
3. **Dr. Olsen's notebooks** (Google Colab): run `04` and `05` on `company_years.csv`. Save the outputs as `sec_company_size_by_year.csv` and `sec_historical_sic_by_year.csv`.
4. **Back to SQL Server.** Import `company_year_dataset_2006_2022.csv`, `sec_company_size_by_year.csv` and `sec_historical_sic_by_year.csv` with Import Flat File as `COMPANY_YEAR_TRADES`, `SEC_COMPANY_SIZE` and `SEC_HISTORICAL_SIC`. Keep CIK as text; allow nulls. Run Q5 (expect 2,546 / 2,546 / 101,521), then Q6 to Q10, Q14 and Q17.
5. **Export.** Run Q16 with column headers turned on and save `final_dataset.csv`. Save the Q14 result as `quarterly_view_casino_insider.csv`.
6. **Analysis.** Open `notebooks/06_main_analysis.ipynb` and `07_quarterly_casino_activity.ipynb` in Colab, set `PATH` in the first cell, and Run all. Results should match the report (for example, the H1 regression casino coefficient of -0.394, p = 0.009).

## Data sources

- SEC Form 4 database (casinofire), provided by Dr. David Olsen for the course
- SEC Financial Statement Data Sets and EDGAR submissions API (current SIC codes)
- SEC XBRL Company Facts (total assets, through Dr. Olsen's Company Size notebook)
- SEC EDGAR filing headers (year-specific SIC codes, through Dr. Olsen's Historical SIC notebook)

Data files are not stored in this repository because of their size. `data/README.md` lists them.

## DOI

[Add Zenodo DOI after the v1.0 release]
