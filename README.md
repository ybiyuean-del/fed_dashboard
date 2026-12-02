# Fed Communication Tracker

An R Shiny dashboard comparing the tone of FOMC post-meeting statements with subsequent interest-rate actions, macroeconomic conditions and Treasury yield reactions.

[Live dashboard](https://peppermint.shinyapps.io/Final_Project_deploy/) — updated with the corrected meeting decisions, historical macro alignment and daily-yield window descriptions; the original URL is unchanged.

This repository packages the deployment version. The corrected snapshot contains **85 statements, 2015-01-28 through 2025-06-18**, including the March 2020 emergency announcements. It is a fixed research sample, not a live feed.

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
| `preprocessing/03_fetch_macro.R` | Fetch latest monthly outcomes, ALFRED vintage intervals and daily target ranges; write `macro_monthly.csv`, `macro_vintages.csv`, `macro_at_meetings.csv`, `target_daily.csv`, `fomc_rates.csv`. |
| `preprocessing/04_merge_data.R` | Join saved scores, point-in-time macro observations and official daily target ranges; derive next-meeting actions and historical annotations; create `merged_data.csv`. |
| `preprocessing/05_fetch_market.R` | Add 2Y/10Y Treasury yield changes and pre/post trading-day windows. |
| `preprocessing/06_compute_forward_macro.R` | Add 3/6/12-month CPI, PCE and unemployment changes; unavailable future months stay missing. |
| `preprocessing/07_fetch_dotplot.R` | Add quarterly FRED/ALFRED projection fields where available. Missing projections are allowed; these are supplementary fields. |
| `preprocessing/08_classify_market_alignment.R` | Add signal/action alignment and descriptive market-role labels. |
| `preprocessing/time_alignment.R` | Shared vintage selection, target-decision mapping and trading-observation window rules; no network calls. |
| `preprocessing/project_setup.R` | Shared repository-root and FRED-key checks; not a numbered processing step. |
| `tests/validate_data.R` | Check schema, coverage, unique ordered dates, score arithmetic and next-meeting alignment. |
| `tests/test_time_alignment.R` | Regression cases for unpublished/revised macro data, March 2020 emergency cuts and weekend announcements; run by the data validator. |
| `tests/test_market_rules.R` | Targeted regressions for +/-5 bp numerical boundaries and overlapping yield-role conditions. |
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
- **Policy decisions:** actions and basis-point changes come from the daily effective target-range bounds `DFEDTARL` / `DFEDTARU`, not monthly `FEDFUNDS`. For each statement, compare the range on the preceding calendar day with the range on the following calendar day. A change is attributed only if its observed effective date is the statement date or following day; the build rejects unassigned or ambiguous target changes. Retain `policy_before_date`, `policy_after_date`, `policy_effective_date`, and both pre/post bounds. Holds have no new effective-change date. `rate_actual` is the **post-decision target midpoint**, not the effective funds rate.
- **Next action:** `next_meeting_date`, `next_policy_action` and `next_rate_change` refer to the next statement in this fixed sample, including emergency meetings. They are missing at the final statement. Alignment is descriptive, not a forecast-accuracy or causal estimate.
- **Information available at the meeting:** CPI, core CPI, core PCE and unemployment use ALFRED values valid as of the **prior calendar day**. This conservative cutoff deliberately excludes same-day releases because the API provides dates rather than intraday timestamps. Latest observation months may differ by series. Store each series' `_observation_date`, `_known_from` (start of that value's validity interval) and `_vintage_date`, plus `macro_information_cutoff`. YoY rates use the latest observation and its exact year-earlier observation from the same historical vintage, avoiding later revisions and future releases. `_known_from` is not necessarily the original release date.
- **Daily Treasury windows:** each maturity uses its own non-missing daily observations. `dgs2_chg` / `dgs10_chg` measure the previous observation to the first observation on/after the statement. This **announcement window includes pre-announcement movement** and is not an intraday surprise measure. Non-trading-day statements map to the next available observation. Pre-5 is index -1 minus -6; post-h is index +h minus index 0 and excludes the initial announcement window. Actual endpoints are saved in `_previous_date`, `_measurement_date`, `_pre5_start_date`, `_pre5_end_date` and `_post{h}_date`, and displayed in market tooltips. Changes are percentage points; +/-0.05 pp equals 5 bp. Exact endpoints remain neutral, using a 1e-10 pp (1e-8 bp) numerical tolerance; all preprocessing and app classifications share the same rule.
- **Forward macro outcomes:** 3/6/12-month changes are ex-post differences between exact observation months using the latest revised monthly data. They use separate `CoreCPI_forward_base`, `CorePCE_forward_base` and `UNRATE_forward_base` fields, not the older information available at the meeting. An unavailable future month remains missing. These outcomes cannot be used as meeting-time inputs.
- When a yield move opposes the text and matches the next action, the combined label `Yield opposite to text; with next action` preserves both facts; the opposite-to-text summary includes these combined cases. Yield-pattern labels describe direction combinations only; they do not establish that markets absorbed, ignored or anticipated a signal.
- `data/fomc_scores.csv` and all text classification results remain the original saved outputs. Economic alignment corrections change action labels and downstream statistics, not the hawk/dove scores. The classifier source remains pinned to revision `1c0e40cc6f364fe60f92482ffa496f65647f4a34` for optional text rebuilding.
- Dot-plot retrieval tolerates unavailable observations and leaves them missing. A March emergency meeting is not necessarily a projection release. Do not interpret a missing dot as a zero or a hold decision.

## Sources and licensing

Statements: [Federal Reserve FOMC calendars](https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm). Daily target bounds: [DFEDTARL](https://fred.stlouisfed.org/series/DFEDTARL) / [DFEDTARU](https://fred.stlouisfed.org/series/DFEDTARU). Historical macro availability: [ALFRED real-time periods](https://fred.stlouisfed.org/docs/api/fred/realtime_period.html). Macroeconomic and market series: [FRED](https://fred.stlouisfed.org/) and [ALFRED](https://alfred.stlouisfed.org/). Classifier: [gtfintechlab/FOMC-RoBERTa](https://huggingface.co/gtfintechlab/FOMC-RoBERTa), associated with [From Words to Hawkishness](https://github.com/gtfintechlab/fomc-hawkish-dovish).

Project code is MIT licensed. External data and pretrained model weights remain subject to their providers' terms; the project license does not relicense them. Model weights, API keys, rsconnect account metadata and draft projects are not included.
