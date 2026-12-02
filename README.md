# Fed Communication Tracker

An R Shiny dashboard comparing the tone of FOMC post-meeting statements with subsequent interest-rate actions, macroeconomic conditions and Treasury yield reactions.

[Existing deployed dashboard](https://peppermint.shinyapps.io/Final_Project_deploy/)

This repository packages the deployment version, not the exploratory drafts. The committed snapshot contains **85 statements, 2015-01-28 through 2025-06-18**, including the March 2020 emergency announcements. It is a fixed research sample, not a live feed.

## Run the dashboard

Use R 4.5 or newer. From the repository root:

```sh
Rscript setup.R
Rscript run_pipeline.R
Rscript run_app.R
```

`setup.R` installs missing R packages into the ignored `.r-library/` directory. The default pipeline validates the included deployment snapshot; the dashboard requires no API key or Python. `app.R` remains the conventional Shiny deployment entry point. For direct `shiny::runApp()` calls, add `.r-library` to `.libPaths()` first if you used the local installer.

## Rebuild using the saved classifications

`data/fomc_scores.csv` is the original saved classification table supplied with the local project (`Macro Econ/R/data/fomc_scores.csv`), not a new model run. It has 85 records and matches the classification columns of the deployment snapshot exactly. The file is CSV, which Excel can open; no separate `.xlsx` file is required. Its SHA-256 is `0129140634477e18efd86b77af65208c258a867c7c4cc190e9b8dcdc75c65743`.

The original workflow downloads FOMC post-meeting statements from the Federal Reserve, splits them into sentences, classifies sentences with `gtfintechlab/FOMC-RoBERTa` (dovish, hawkish, neutral), and aggregates sentence counts into a statement-level score. The saved table contains dates, event type, speaker, sentence counts, hawkish/dovish shares and the aggregate score. `04_merge_data.R` combines these saved scores with FRED macro and rate data; steps 05–08 add market and supplementary measures to produce the dashboard dataset.

To rebuild from these existing classifications, set `FRED_API_KEY` in `.Renviron` as described below, then run:

```sh
Rscript setup.R
Rscript run_pipeline.R --from-scores
Rscript run_app.R
```

This route uses the supplied classifications and fetches the economic data. It needs no Python, model download or Hugging Face login. The API key is personal configuration and is excluded from Git.

## Rebuild from statement text

Use Python 3.11–3.13 with PyTorch support. To rerun model classification, install the Python packages in your preferred virtual environment:

```sh
python -m pip install -r requirements.txt
```

Copy `.Renviron.example` to `.Renviron` and set your own `FRED_API_KEY`. Obtain a key from [FRED](https://fred.stlouisfed.org/docs/api/api_key.html). Set `PYTHON` to the absolute interpreter path if `python` is not the correct environment. Restart R after editing `.Renviron`.

```sh
Rscript setup.R
Rscript run_pipeline.R --refresh
Rscript run_app.R
```

The original model currently requires Hugging Face access approval and authentication. Request access on the model page, then run `hf auth login` in your Python environment before rebuilding; never commit a token. You can use `HF_HOME` to choose a private local cache directory.

The refresh requires internet access to federalreserve.gov, FRED/ALFRED and Hugging Face. The first classification run downloads approximately 1.4 GB of model weights; CPU inference can take several minutes. A refresh overwrites `data/merged_data.csv`; keep a copy if you want to retain the original deployment snapshot. Other intermediate CSV files are generated automatically and ignored by Git. The required saved classification input is included.

## Files and execution order

| File | Purpose and output |
| --- | --- |
| `setup.R` | Install all R dependencies locally. |
| `run_pipeline.R` | Validate snapshot, or rebuild with saved scores (`--from-scores`) or statement text (`--refresh`). Stops on a failed step. |
| `preprocessing/01_fetch_fomc.R` | Fetch the 85 fixed statement URLs; write `data/fomc_statements.csv`; reject incomplete downloads. |
| `preprocessing/02_classify_statements.py` | Split statements into sentences, run FOMC-RoBERTa; write `fomc_scores.csv` and sentence-level `fomc_sentence_detail.csv`. |
| `preprocessing/03_fetch_macro.R` | Fetch monthly, daily and quarterly FRED series; write `macro_monthly.csv`, `macro_daily.csv`, `gdp_quarterly.csv`, `fomc_rates.csv`. Includes 2014 observations for initial YoY calculations. |
| `preprocessing/04_merge_data.R` | Join scores, macro observations and rate proxies; derive next-meeting actions and historical annotations; create `merged_data.csv`. |
| `preprocessing/05_fetch_market.R` | Add 2Y/10Y Treasury yield changes and pre/post trading-day windows. |
| `preprocessing/06_compute_forward_macro.R` | Add 3/6/12-month CPI, PCE and unemployment changes; unavailable future months stay missing. |
| `preprocessing/07_fetch_dotplot.R` | Add quarterly FRED/ALFRED projection fields where available. Missing projections are allowed; these are supplementary fields. |
| `preprocessing/08_classify_market_alignment.R` | Add signal/action alignment and descriptive market-role labels. |
| `preprocessing/project_setup.R` | Shared repository-root and FRED-key checks; not a numbered processing step. |
| `tests/validate_data.R` | Check schema, coverage, unique ordered dates, score arithmetic and next-meeting alignment. |
| `tests/smoke_app.R` | Construct the app and exercise dashboard outputs with representative inputs. |
| `run_app.R` | Launch Shiny with the local package library. |
| `app.R` | Dashboard layout, filters, plots, tables and reactive calculations. |
| `data/fomc_scores.csv` | Original saved statement-level classifications used as rebuild input. |
| `data/merged_data.csv` | Processed deployment snapshot used by the dashboard. |
| `requirements.txt` | Pinned Python dependencies for classification. |
| `.Renviron.example` | Placeholder configuration; contains no credentials. |
| `.gitignore` | Exclude credentials, environments, intermediate data and deployment account metadata. |
| `.github/workflows/check.yml` | Validate the committed data and smoke-test the app in GitHub Actions. |
| `LICENSE` | MIT license for project code. |

The runner files have descriptive names because they are entry points. Numbered filenames refer strictly to preprocessing execution order. Forward-macro and projection fields are retained for completeness of the deployed dataset; the current interface focuses on tone, actions, macro context and market reactions.

## Method and interpretation

- Sentence labels follow the original classifier: 0 dovish, 1 hawkish, 2 neutral. Statement score = `(hawkish sentences - dovish sentences) / all sentences`; thresholds above +0.10 and below -0.10 define hawkish and dovish signals.
- **Policy actions are proxies:** the original project differences monthly average `FEDFUNDS` values at successive statement months, using +/-10 basis points to label hike/cut. These are not official meeting-by-meeting target-rate decisions. Two announcements in the same month share a monthly rate; the first meeting has no preceding observation. `next_policy_action` is the following row's proxy, and is missing for the final statement.
- Monthly macro series are aligned by observation month, not publication date. Revised FRED data can contain information unavailable at the meeting; this is descriptive analysis, not a real-time forecasting backtest.
- Treasury changes are in percentage points; +/-0.05 percentage points (5 bp) defines market direction. Statement-day change is the selected trading day's close minus the previous close. Pre-5 is day -1 minus day -6; post-h is day +h minus the selected day's close. Non-trading-day announcements map to the next available trading day. These windows can reflect other news and do not establish causation.
- Labels such as “Market absorbed signal” are rule-based descriptions, not estimates of causal mediation.
- The committed CSV preserves the original deployed results, including missing early YoY fields. Refresh repairs initial YoY history, missing first-action handling, future-month lookup and projection vintage selection; refreshed values can differ. The classifier is pinned to model revision `1c0e40cc6f364fe60f92482ffa496f65647f4a34`. External data revisions and R dependency updates also prevent byte-for-byte reproduction of the historical snapshot.
- Dot-plot retrieval tolerates unavailable observations and leaves them missing. A March emergency meeting is not necessarily a projection release. Do not interpret a missing dot as a zero or a hold decision.

## Sources and licensing

Statements: [Federal Reserve FOMC calendars](https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm). Macroeconomic and market series: [FRED](https://fred.stlouisfed.org/) and [ALFRED](https://alfred.stlouisfed.org/). Classifier: [gtfintechlab/FOMC-RoBERTa](https://huggingface.co/gtfintechlab/FOMC-RoBERTa), associated with [From Words to Hawkishness](https://github.com/gtfintechlab/fomc-hawkish-dovish).

Project code is MIT licensed. External data and pretrained model weights remain subject to their providers' terms; the project license does not relicense them. Model weights, API keys, rsconnect account metadata and draft projects are not included.
